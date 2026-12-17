import Foundation

// A small rigid-body world for the sticker pile: oriented boxes, gravity, friction, a little
// bounce, and stacking that comes to rest. It's a Swift port of Erin Catto's Box2D-Lite
// solver (box-box clipping, accumulated impulses, warm starting), plus what a sticker pile
// needs: restitution, sleep, and a soft "upright" spring so words never end up on their side.
//
// Pure Foundation, no UI. Screen axes: x right, y down, so positive angles turn clockwise,
// the same way SwiftUI's `rotationEffect` does. Units are points and seconds.

/// Where a board piece is: its center in the `.lesson` space, and its turn in degrees.
struct Pose: Equatable, Sendable {
    var center: CGPoint
    /// Degrees, clockwise.
    var angle: Double
}

// MARK: - Math

struct Vec2: Equatable, Sendable {
    var x: Double
    var y: Double

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    init(_ point: CGPoint) {
        self.init(Double(point.x), Double(point.y))
    }

    static let zero = Vec2(0, 0)

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
    var length: Double { (x * x + y * y).squareRoot() }
    var absolute: Vec2 { Vec2(abs(x), abs(y)) }

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    static func * (s: Double, a: Vec2) -> Vec2 { Vec2(s * a.x, s * a.y) }
    static func += (a: inout Vec2, b: Vec2) { a = a + b }
    static func -= (a: inout Vec2, b: Vec2) { a = a - b }

    func dot(_ b: Vec2) -> Double { x * b.x + y * b.y }
    /// The z component of the 3D cross product.
    func cross(_ b: Vec2) -> Double { x * b.y - y * b.x }
}

/// s × v, for an angular velocity s.
private func cross(_ s: Double, _ v: Vec2) -> Vec2 { Vec2(-s * v.y, s * v.x) }
/// v × s.
private func cross(_ v: Vec2, _ s: Double) -> Vec2 { Vec2(s * v.y, -s * v.x) }

struct Mat22: Sendable {
    var col1: Vec2
    var col2: Vec2

    init(col1: Vec2, col2: Vec2) {
        self.col1 = col1
        self.col2 = col2
    }

    init(angle: Double) {
        let c = cos(angle), s = sin(angle)
        col1 = Vec2(c, s)
        col2 = Vec2(-s, c)
    }

    var transposed: Mat22 { Mat22(col1: Vec2(col1.x, col2.x), col2: Vec2(col1.y, col2.y)) }
    var absolute: Mat22 { Mat22(col1: col1.absolute, col2: col2.absolute) }

    static func * (m: Mat22, v: Vec2) -> Vec2 {
        Vec2(m.col1.x * v.x + m.col2.x * v.y, m.col1.y * v.x + m.col2.y * v.y)
    }

    static func * (a: Mat22, b: Mat22) -> Mat22 {
        Mat22(col1: a * b.col1, col2: a * b.col2)
    }
}

// MARK: - Bodies

/// One box in the world: a sticker's visible outline, a decoration, or a wall.
struct PhysicsBody: Sendable {
    let id: String
    var halfSize: Vec2
    var position: Vec2
    /// Radians, clockwise.
    var angle: Double
    var velocity = Vec2.zero
    /// Radians per second, clockwise.
    var angularVelocity = 0.0
    var friction = 0.35
    var restitution = 0.12
    /// Past this many radians either way, a soft spring turns the body back toward level, so a
    /// word never lies on its side or upside down. Zero means no limit.
    var uprightLimit = 0.0

    private(set) var invMass: Double
    private(set) var invInertia: Double
    /// Set by the world when the body is added; orders contact pairs.
    fileprivate(set) var handle = 0

    var isStatic: Bool { invMass == 0 }

    /// A dynamic body. Mass follows area, so a long phrase pushes a short word around, not
    /// the other way round.
    init(id: String, size: CGSize, center: CGPoint, degrees: Double = 0) {
        self.id = id
        let w = max(1, Double(size.width)), h = max(1, Double(size.height))
        halfSize = Vec2(w / 2, h / 2)
        position = Vec2(center)
        angle = degrees * .pi / 180
        let mass = w * h / 1000
        invMass = 1 / mass
        invInertia = 1 / (mass * (w * w + h * h) / 12)
    }

    /// A static body: the floor and the walls.
    static func wall(id: String, rect: CGRect, friction: Double) -> PhysicsBody {
        var body = PhysicsBody(id: id, size: rect.size, center: CGPoint(x: rect.midX, y: rect.midY))
        body.invMass = 0
        body.invInertia = 0
        body.friction = friction
        body.restitution = 0.1
        return body
    }

    var pose: Pose {
        Pose(center: position.cgPoint, angle: angle * 180 / .pi)
    }

    /// Half the axis-aligned bounding box.
    var halfExtent: Vec2 {
        Mat22(angle: angle).absolute * halfSize
    }

    mutating func resize(to size: CGSize) {
        let w = max(1, Double(size.width)), h = max(1, Double(size.height))
        halfSize = Vec2(w / 2, h / 2)
        guard !isStatic else { return }
        let mass = w * h / 1000
        invMass = 1 / mass
        invInertia = 1 / (mass * (w * w + h * h) / 12)
    }
}

// MARK: - World

/// The sticker pile. Add bodies (now or after a delay, for a staggered drop), pull them out
/// when a finger lifts one, and advance it with the display clock. It falls asleep once
/// everything has been still for a moment, so the board's timeline can stop ticking.
final class PhysicsWorld {
    struct Tuning: Sendable {
        /// Points per second squared. The reference drop measures about 1,400.
        var gravity = 1500.0
        /// Downward speed a dropped piece already has when it appears above the screen, so it
        /// enters fast rather than drifting in.
        var entrySpeed = 620.0
        var step = 1.0 / 120
        var iterations = 10
        /// Overlap allowed before position correction pushes back, in points.
        var slop = 0.5
        var biasFactor = 0.2
        /// Caps how fast overlaps are pushed apart, so a sticker dropped into the pile nestles in
        /// instead of exploding out.
        var maxCorrectionSpeed = 260.0
        var linearDamping = 0.05
        var angularDamping = 1.2
        /// The upright spring. Stiff enough that words settle readable (within about 25°), soft
        /// enough that they still lean on each other.
        var uprightStiffness = 900.0
        var uprightDamping = 28.0
        var maxSpeed = 2600.0
        var maxSpin = 16.0
        var sleepSpeed = 6.0
        var sleepSpin = 0.1
        /// Still for this long, the world sleeps.
        var sleepDelay = 0.3
        /// Settled, judged by distance rather than speed: if nothing has moved more than
        /// `settleDistance` points or turned more than `settleTurn` radians over `settleWindow`
        /// seconds, the world sleeps. A pile with a word gently creeping against the upright
        /// spring is settled to the eye long before its speeds are all near zero.
        var settleWindow = 0.25
        var settleDistance = 1.0
        var settleTurn = 0.02
        /// Awake for this long, the world sleeps anyway, so a jittery pile can't keep the
        /// display clock running forever.
        var maxAwake = 7.0
    }

    var tuning: Tuning

    private(set) var bodies: [PhysicsBody] = []
    private var pending: [(time: Double, body: PhysicsBody)] = []
    private var arbiters: [Arbiter] = []
    private var warmStart: [PairKey: [Contact]] = [:]
    private var nextHandle = 1

    /// Simulated seconds since the world was made.
    private(set) var time = 0.0
    private(set) var isAsleep = true
    private var accumulator = 0.0
    private var lastClock: Double?
    private var stillFor = 0.0
    private var awakeFor = 0.0
    private var checkpoint: [Int: (position: Vec2, angle: Double)] = [:]
    private var checkpointAge = 0.0

    init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    // MARK: Contents

    /// Every moving body's pose, keyed by id.
    var poses: [String: Pose] {
        var result: [String: Pose] = [:]
        for body in bodies where !body.isStatic {
            result[body.id] = body.pose
        }
        return result
    }

    func body(_ id: String) -> PhysicsBody? {
        bodies.first { $0.id == id }
    }

    func contains(_ id: String) -> Bool {
        bodies.contains { $0.id == id && !$0.isStatic }
    }

    func isPending(_ id: String) -> Bool {
        pending.contains { $0.body.id == id }
    }

    /// The floor and two walls, around `rect`. The walls reach far up, so pieces dropped from
    /// above the screen are inside them the whole way down.
    func setBounds(_ rect: CGRect) {
        bodies.removeAll { $0.isStatic }
        let t: CGFloat = 400
        let reach: CGFloat = 8000
        insert(.wall(id: "floor", rect: CGRect(x: rect.minX - t, y: rect.maxY, width: rect.width + t * 2, height: t), friction: 0.7))
        insert(.wall(id: "wall.left", rect: CGRect(x: rect.minX - t, y: rect.maxY - reach, width: t, height: reach + t), friction: 0.25))
        insert(.wall(id: "wall.right", rect: CGRect(x: rect.maxX, y: rect.maxY - reach, width: t, height: reach + t), friction: 0.25))
        wake()
    }

    /// Adds a body now, or `delay` simulated seconds from now.
    func add(_ body: PhysicsBody, after delay: Double = 0) {
        remove(body.id)
        if delay > 0 {
            pending.append((time + delay, body))
            pending.sort { $0.time < $1.time }
        } else {
            insert(body)
        }
        wake()
    }

    /// Takes a body out (a finger lifted it) and returns where it was. The rest wake up and
    /// fall into the gap.
    @discardableResult
    func remove(_ id: String) -> Pose? {
        pending.removeAll { $0.body.id == id }
        guard let index = bodies.firstIndex(where: { $0.id == id && !$0.isStatic }) else { return nil }
        let body = bodies.remove(at: index)
        arbiters.removeAll()
        warmStart = warmStart.filter { $0.key.a != body.handle && $0.key.b != body.handle }
        wake()
        return body.pose
    }

    /// Takes every moving body out, pending ones included. Walls stay.
    func removeAllPieces() {
        pending.removeAll()
        bodies.removeAll { !$0.isStatic }
        arbiters.removeAll()
        warmStart.removeAll()
    }

    func resize(_ id: String, to size: CGSize) {
        guard let index = bodies.firstIndex(where: { $0.id == id }) else { return }
        bodies[index].resize(to: size)
        wake()
    }

    func wake() {
        isAsleep = false
        stillFor = 0
        awakeFor = 0
        checkpoint = [:]
        checkpointAge = 0
    }

    // MARK: Time

    /// Steps the world up to `clock` (seconds, any epoch) in fixed steps. The first call after
    /// waking only starts the clock. Long gaps are capped, so a hitch never makes it jump.
    func advance(toClock clock: Double) {
        guard !isAsleep else {
            lastClock = nil
            return
        }
        guard let last = lastClock else {
            lastClock = clock
            return
        }
        lastClock = clock
        accumulator += min(max(clock - last, 0), 1.0 / 20)
        while accumulator >= tuning.step, !isAsleep {
            step()
            accumulator -= tuning.step
        }
        if isAsleep { accumulator = 0 }
    }

    /// Runs the world until it sleeps: for Reduce Motion, previews and tests.
    func settle(maxSeconds: Double = 12) {
        wake()
        let steps = Int(maxSeconds / tuning.step)
        for _ in 0..<steps where !isAsleep {
            step()
        }
        if !isAsleep { fallAsleep() }
    }

    /// One fixed step.
    func step() {
        let dt = tuning.step
        time += dt
        while let first = pending.first, first.time <= time + 1e-9 {
            pending.removeFirst()
            insert(first.body)
        }

        broadPhase()
        integrateForces(dt)

        let invDt = 1 / dt
        for index in arbiters.indices { restitutionPass(&arbiters[index]) }
        for index in arbiters.indices { preStep(&arbiters[index], invDt: invDt) }
        for _ in 0..<tuning.iterations {
            for index in arbiters.indices { applyImpulse(&arbiters[index]) }
        }
        warmStart = Dictionary(uniqueKeysWithValues: arbiters.map { ($0.key, $0.contacts) })

        integrateVelocities(dt)
        updateSleep(dt)
    }

    // MARK: Private

    private func insert(_ body: PhysicsBody) {
        var body = body
        body.handle = nextHandle
        nextHandle += 1
        bodies.append(body)
    }

    private func integrateForces(_ dt: Double) {
        let t = tuning
        for i in bodies.indices where !bodies[i].isStatic {
            var b = bodies[i]
            b.velocity += dt * Vec2(0, t.gravity)
            if b.uprightLimit > 0 {
                let excess = abs(b.angle) - b.uprightLimit
                if excess > 0 {
                    let toward = b.angle > 0 ? -1.0 : 1.0
                    b.angularVelocity += dt * (toward * t.uprightStiffness * excess - t.uprightDamping * b.angularVelocity)
                }
            }
            b.velocity = (1 / (1 + dt * t.linearDamping)) * b.velocity
            b.angularVelocity /= 1 + dt * t.angularDamping
            bodies[i] = b
        }
    }

    private func integrateVelocities(_ dt: Double) {
        let t = tuning
        for i in bodies.indices where !bodies[i].isStatic {
            var b = bodies[i]
            let speed = b.velocity.length
            if speed > t.maxSpeed { b.velocity = (t.maxSpeed / speed) * b.velocity }
            b.angularVelocity = min(t.maxSpin, max(-t.maxSpin, b.angularVelocity))
            b.position += dt * b.velocity
            b.angle += dt * b.angularVelocity
            if b.angle > .pi { b.angle -= 2 * .pi }
            if b.angle < -.pi { b.angle += 2 * .pi }
            bodies[i] = b
        }
    }

    private func updateSleep(_ dt: Double) {
        awakeFor += dt
        let isStill = pending.isEmpty && bodies.allSatisfy { body in
            body.isStatic
                || (body.velocity.length < tuning.sleepSpeed && abs(body.angularVelocity) < tuning.sleepSpin)
        }
        stillFor = isStill ? stillFor + dt : 0
        if stillFor >= tuning.sleepDelay || (awakeFor >= tuning.maxAwake && pending.isEmpty) {
            fallAsleep()
            return
        }

        // Every `settleWindow`, compare with where everything was last time.
        checkpointAge += dt
        guard checkpointAge >= tuning.settleWindow else { return }
        let isSettled = pending.isEmpty && !checkpoint.isEmpty && bodies.allSatisfy { body in
            guard !body.isStatic else { return true }
            guard let then = checkpoint[body.handle] else { return false }
            return (body.position - then.position).length < tuning.settleDistance
                && abs(body.angle - then.angle) < tuning.settleTurn
        }
        if isSettled {
            fallAsleep()
            return
        }
        checkpoint = [:]
        for body in bodies where !body.isStatic {
            checkpoint[body.handle] = (body.position, body.angle)
        }
        checkpointAge = 0
    }

    private func fallAsleep() {
        for i in bodies.indices {
            bodies[i].velocity = .zero
            bodies[i].angularVelocity = 0
        }
        isAsleep = true
        lastClock = nil
        accumulator = 0
    }

    // MARK: Contacts

    /// O(n²) with a bounding-circle reject: there are never more than about twenty bodies.
    private func broadPhase() {
        var next: [Arbiter] = []
        for i in bodies.indices {
            for j in (i + 1)..<bodies.count {
                let a = bodies[i], b = bodies[j]
                if a.isStatic && b.isStatic { continue }
                if !a.isStatic && !b.isStatic {
                    let reach = a.halfSize.length + b.halfSize.length
                    let d = b.position - a.position
                    if d.dot(d) > reach * reach { continue }
                }
                // Handles grow with insertion order, so a < b here.
                let key = PairKey(a: a.handle, b: b.handle)
                var contacts = collide(a, b)
                if contacts.isEmpty { continue }
                if let old = warmStart[key] {
                    for k in contacts.indices {
                        if let match = old.first(where: { $0.feature == contacts[k].feature }) {
                            contacts[k].pn = match.pn
                            contacts[k].pt = match.pt
                        }
                    }
                }
                next.append(Arbiter(
                    key: key, i1: i, i2: j, contacts: contacts,
                    friction: (a.friction * b.friction).squareRoot(),
                    restitution: max(a.restitution, b.restitution)
                ))
            }
        }
        arbiters = next
    }

    /// Bounce: a target separating speed for contacts closing faster than a gentle touch.
    private func restitutionPass(_ arb: inout Arbiter) {
        let b1 = bodies[arb.i1], b2 = bodies[arb.i2]
        for k in arb.contacts.indices {
            let c = arb.contacts[k]
            let r1 = c.position - b1.position
            let r2 = c.position - b2.position
            let dv = b2.velocity + cross(b2.angularVelocity, r2) - b1.velocity - cross(b1.angularVelocity, r1)
            let vn = dv.dot(c.normal)
            arb.contacts[k].bounce = vn < -90 ? -arb.restitution * vn : 0
        }
    }

    private func preStep(_ arb: inout Arbiter, invDt: Double) {
        var b1 = bodies[arb.i1], b2 = bodies[arb.i2]
        for k in arb.contacts.indices {
            var c = arb.contacts[k]
            let r1 = c.position - b1.position
            let r2 = c.position - b2.position

            let rn1 = r1.dot(c.normal), rn2 = r2.dot(c.normal)
            var kNormal = b1.invMass + b2.invMass
            kNormal += b1.invInertia * (r1.dot(r1) - rn1 * rn1) + b2.invInertia * (r2.dot(r2) - rn2 * rn2)
            c.massNormal = 1 / kNormal

            let tangent = cross(c.normal, 1)
            let rt1 = r1.dot(tangent), rt2 = r2.dot(tangent)
            var kTangent = b1.invMass + b2.invMass
            kTangent += b1.invInertia * (r1.dot(r1) - rt1 * rt1) + b2.invInertia * (r2.dot(r2) - rt2 * rt2)
            c.massTangent = 1 / kTangent

            let push = -tuning.biasFactor * invDt * min(0, c.separation + tuning.slop)
            c.bias = max(min(push, tuning.maxCorrectionSpeed), c.bounce)

            // Warm start with last step's impulses.
            let p = c.pn * c.normal + c.pt * tangent
            b1.velocity -= b1.invMass * p
            b1.angularVelocity -= b1.invInertia * r1.cross(p)
            b2.velocity += b2.invMass * p
            b2.angularVelocity += b2.invInertia * r2.cross(p)

            arb.contacts[k] = c
        }
        bodies[arb.i1] = b1
        bodies[arb.i2] = b2
    }

    private func applyImpulse(_ arb: inout Arbiter) {
        var b1 = bodies[arb.i1], b2 = bodies[arb.i2]
        for k in arb.contacts.indices {
            var c = arb.contacts[k]
            c.r1 = c.position - b1.position
            c.r2 = c.position - b2.position

            // Normal impulse, accumulated and clamped so contacts only push.
            var dv = b2.velocity + cross(b2.angularVelocity, c.r2) - b1.velocity - cross(b1.angularVelocity, c.r1)
            let vn = dv.dot(c.normal)
            var dPn = c.massNormal * (-vn + c.bias)
            let pn0 = c.pn
            c.pn = max(pn0 + dPn, 0)
            dPn = c.pn - pn0

            let pn = dPn * c.normal
            b1.velocity -= b1.invMass * pn
            b1.angularVelocity -= b1.invInertia * c.r1.cross(pn)
            b2.velocity += b2.invMass * pn
            b2.angularVelocity += b2.invInertia * c.r2.cross(pn)

            // Friction, bounded by the normal impulse.
            dv = b2.velocity + cross(b2.angularVelocity, c.r2) - b1.velocity - cross(b1.angularVelocity, c.r1)
            let tangent = cross(c.normal, 1)
            let vt = dv.dot(tangent)
            var dPt = c.massTangent * -vt
            let maxPt = arb.friction * c.pn
            let pt0 = c.pt
            c.pt = min(maxPt, max(-maxPt, pt0 + dPt))
            dPt = c.pt - pt0

            let pt = dPt * tangent
            b1.velocity -= b1.invMass * pt
            b1.angularVelocity -= b1.invInertia * c.r1.cross(pt)
            b2.velocity += b2.invMass * pt
            b2.angularVelocity += b2.invInertia * c.r2.cross(pt)

            arb.contacts[k] = c
        }
        bodies[arb.i1] = b1
        bodies[arb.i2] = b2
    }
}

// MARK: - Contact data

private struct PairKey: Hashable {
    let a: Int
    let b: Int
}

/// Which edges a contact point came from, so it can be matched across steps for warm starting.
private struct FeaturePair: Equatable {
    var inEdge1: UInt8 = 0
    var outEdge1: UInt8 = 0
    var inEdge2: UInt8 = 0
    var outEdge2: UInt8 = 0

    mutating func flip() {
        swap(&inEdge1, &inEdge2)
        swap(&outEdge1, &outEdge2)
    }
}

private struct Contact {
    var position: Vec2
    /// From body 1 to body 2.
    var normal: Vec2
    /// Negative when overlapping.
    var separation: Double
    var feature: FeaturePair
    var r1 = Vec2.zero
    var r2 = Vec2.zero
    var pn = 0.0
    var pt = 0.0
    var massNormal = 0.0
    var massTangent = 0.0
    var bias = 0.0
    var bounce = 0.0
}

private struct Arbiter {
    let key: PairKey
    let i1: Int
    let i2: Int
    var contacts: [Contact]
    let friction: Double
    let restitution: Double
}

// MARK: - Box-box collision (Box2D-Lite)
//
// Box vertex and edge numbering, in the box's own frame:
//
//        e1
//   v2 ------ v1
//    |        |
// e2 |        | e4
//    |        |
//   v3 ------ v4
//        e3

private enum Edge {
    static let none: UInt8 = 0
    static let e1: UInt8 = 1
    static let e2: UInt8 = 2
    static let e3: UInt8 = 3
    static let e4: UInt8 = 4
}

private struct ClipVertex {
    var v = Vec2.zero
    var fp = FeaturePair()
}

private func clipSegmentToLine(_ vIn: [ClipVertex], normal: Vec2, offset: Double, clipEdge: UInt8) -> [ClipVertex] {
    var out: [ClipVertex] = []
    let d0 = normal.dot(vIn[0].v) - offset
    let d1 = normal.dot(vIn[1].v) - offset

    if d0 <= 0 { out.append(vIn[0]) }
    if d1 <= 0 { out.append(vIn[1]) }

    if d0 * d1 < 0 {
        let interp = d0 / (d0 - d1)
        var v = ClipVertex()
        v.v = vIn[0].v + interp * (vIn[1].v - vIn[0].v)
        if d0 > 0 {
            v.fp = vIn[0].fp
            v.fp.inEdge1 = clipEdge
            v.fp.inEdge2 = Edge.none
        } else {
            v.fp = vIn[1].fp
            v.fp.outEdge1 = clipEdge
            v.fp.outEdge2 = Edge.none
        }
        out.append(v)
    }
    return out
}

private func incidentEdge(h: Vec2, pos: Vec2, rot: Mat22, normal: Vec2) -> [ClipVertex] {
    // The normal is from the reference box. Bring it into the incident box's frame and flip it.
    let n = -(rot.transposed * normal)
    let nAbs = n.absolute
    var c = [ClipVertex(), ClipVertex()]

    if nAbs.x > nAbs.y {
        if n.x > 0 {
            c[0].v = Vec2(h.x, -h.y); c[0].fp.inEdge2 = Edge.e3; c[0].fp.outEdge2 = Edge.e4
            c[1].v = Vec2(h.x, h.y); c[1].fp.inEdge2 = Edge.e4; c[1].fp.outEdge2 = Edge.e1
        } else {
            c[0].v = Vec2(-h.x, h.y); c[0].fp.inEdge2 = Edge.e1; c[0].fp.outEdge2 = Edge.e2
            c[1].v = Vec2(-h.x, -h.y); c[1].fp.inEdge2 = Edge.e2; c[1].fp.outEdge2 = Edge.e3
        }
    } else {
        if n.y > 0 {
            c[0].v = Vec2(h.x, h.y); c[0].fp.inEdge2 = Edge.e4; c[0].fp.outEdge2 = Edge.e1
            c[1].v = Vec2(-h.x, h.y); c[1].fp.inEdge2 = Edge.e1; c[1].fp.outEdge2 = Edge.e2
        } else {
            c[0].v = Vec2(-h.x, -h.y); c[0].fp.inEdge2 = Edge.e2; c[0].fp.outEdge2 = Edge.e3
            c[1].v = Vec2(h.x, -h.y); c[1].fp.inEdge2 = Edge.e3; c[1].fp.outEdge2 = Edge.e4
        }
    }

    c[0].v = pos + rot * c[0].v
    c[1].v = pos + rot * c[1].v
    return c
}

/// Up to two contact points between two boxes, with the normal pointing from `a` to `b`.
private func collide(_ a: PhysicsBody, _ b: PhysicsBody) -> [Contact] {
    enum Axis { case faceAX, faceAY, faceBX, faceBY }

    let hA = a.halfSize, hB = b.halfSize
    let posA = a.position, posB = b.position
    let rotA = Mat22(angle: a.angle), rotB = Mat22(angle: b.angle)
    let rotAT = rotA.transposed, rotBT = rotB.transposed

    let dp = posB - posA
    let dA = rotAT * dp
    let dB = rotBT * dp

    let c = rotAT * rotB
    let absC = c.absolute
    let absCT = absC.transposed

    // Separating axis test on A's faces, then B's.
    let faceA = dA.absolute - hA - absC * hB
    if faceA.x > 0 || faceA.y > 0 { return [] }
    let faceB = dB.absolute - absCT * hA - hB
    if faceB.x > 0 || faceB.y > 0 { return [] }

    // Pick the reference face, preferring A's for stability.
    var axis = Axis.faceAX
    var separation = faceA.x
    var normal = dA.x > 0 ? rotA.col1 : -rotA.col1

    let relativeTol = 0.95
    let absoluteTol = 0.01

    if faceA.y > relativeTol * separation + absoluteTol * hA.y {
        axis = .faceAY
        separation = faceA.y
        normal = dA.y > 0 ? rotA.col2 : -rotA.col2
    }
    if faceB.x > relativeTol * separation + absoluteTol * hB.x {
        axis = .faceBX
        separation = faceB.x
        normal = dB.x > 0 ? rotB.col1 : -rotB.col1
    }
    if faceB.y > relativeTol * separation + absoluteTol * hB.y {
        axis = .faceBY
        separation = faceB.y
        normal = dB.y > 0 ? rotB.col2 : -rotB.col2
    }

    // The clipping planes, and the incident edge to clip.
    let frontNormal: Vec2
    let sideNormal: Vec2
    let front: Double
    let negSide: Double
    let posSide: Double
    let negEdge: UInt8
    let posEdge: UInt8
    let incident: [ClipVertex]

    switch axis {
    case .faceAX:
        frontNormal = normal
        front = posA.dot(frontNormal) + hA.x
        sideNormal = rotA.col2
        let side = posA.dot(sideNormal)
        negSide = -side + hA.y
        posSide = side + hA.y
        negEdge = Edge.e3
        posEdge = Edge.e1
        incident = incidentEdge(h: hB, pos: posB, rot: rotB, normal: frontNormal)
    case .faceAY:
        frontNormal = normal
        front = posA.dot(frontNormal) + hA.y
        sideNormal = rotA.col1
        let side = posA.dot(sideNormal)
        negSide = -side + hA.x
        posSide = side + hA.x
        negEdge = Edge.e2
        posEdge = Edge.e4
        incident = incidentEdge(h: hB, pos: posB, rot: rotB, normal: frontNormal)
    case .faceBX:
        frontNormal = -normal
        front = posB.dot(frontNormal) + hB.x
        sideNormal = rotB.col2
        let side = posB.dot(sideNormal)
        negSide = -side + hB.y
        posSide = side + hB.y
        negEdge = Edge.e3
        posEdge = Edge.e1
        incident = incidentEdge(h: hA, pos: posA, rot: rotA, normal: frontNormal)
    case .faceBY:
        frontNormal = -normal
        front = posB.dot(frontNormal) + hB.y
        sideNormal = rotB.col1
        let side = posB.dot(sideNormal)
        negSide = -side + hB.x
        posSide = side + hB.x
        negEdge = Edge.e2
        posEdge = Edge.e4
        incident = incidentEdge(h: hA, pos: posA, rot: rotA, normal: frontNormal)
    }

    // Clip the incident edge against the reference face's side planes.
    let clip1 = clipSegmentToLine(incident, normal: -sideNormal, offset: negSide, clipEdge: negEdge)
    if clip1.count < 2 { return [] }
    let clip2 = clipSegmentToLine(clip1, normal: sideNormal, offset: posSide, clipEdge: posEdge)
    if clip2.count < 2 { return [] }

    var contacts: [Contact] = []
    for point in clip2.prefix(2) {
        let s = frontNormal.dot(point.v) - front
        guard s <= 0 else { continue }
        var feature = point.fp
        if axis == .faceBX || axis == .faceBY { feature.flip() }
        contacts.append(Contact(
            // Slide the point onto the reference face.
            position: point.v - s * frontNormal,
            normal: normal,
            separation: s,
            feature: feature
        ))
    }
    return contacts
}
