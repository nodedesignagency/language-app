#include <metal_stdlib>
#include <SwiftUI/SwiftUI_Metal.h>
using namespace metal;

// The page's moving patterns (`PatternBackdrop`), drawn a pixel at a time on the GPU so a
// frame costs next to nothing, like Dwell's wrap backgrounds. Each shader is a `colorEffect` on
// a rectangle already filled with the page's color glow (a SwiftUI gradient): it gets that
// color in `color` and lays a pale, textured pattern over it, then a fine grain over all.
//
// Positions are in points; lengths are in points of a 393-wide screen and scale with the width.
// `time` is in seconds and only ever moves things along a loop, so any time is a good frame;
// Reduce Motion holds it at 0, the designed still.
//
// Written in a plain subset of the language (float math, single `.x` or `.r` members, no
// swizzles, no half literals), so the same file also compiles as C++ for preview renders off
// the device.

// MARK: - Texture

/// A color's red, green and blue, as floats.
static float3 pageRGB(half4 color) {
    return float3(float(color.r), float(color.g), float(color.b));
}

/// The finished pixel, opaque.
static half4 pagePixel(float3 rgb, half4 color) {
    return half4(half(rgb.x), half(rgb.y), half(rgb.z), half(1.0f)) * color.a;
}

/// A steady pseudo-random number in 0 to 1 for a point (Dave Hoskins' hash without sine).
static float pageHash(float2 p) {
    float3 q = fract(float3(p.x, p.y, p.x) * 0.1031f);
    q += dot(q, float3(q.y, q.z, q.x) + 33.33f);
    return fract((q.x + q.y) * q.z);
}

/// Smooth value noise in 0 to 1: one bump about every unit.
static float pageNoise(float2 p) {
    float2 cell = floor(p);
    float2 f = fract(p);
    float2 u = f * f * (3.0f - 2.0f * f);
    float a = pageHash(cell);
    float b = pageHash(cell + float2(1.0f, 0.0f));
    float c = pageHash(cell + float2(0.0f, 1.0f));
    float d = pageHash(cell + float2(1.0f, 1.0f));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

/// Fine paper grain: every half point a touch lighter or darker, never moving.
static float3 pageGrain(float3 rgb, float2 position, float amount) {
    float g = pageHash(floor(position * 2.0f) + float2(13.0f, 71.0f)) - 0.5f;
    return rgb * (1.0f + g * amount);
}

/// How much of a crayon stroke covers a point `away` points from the stroke's middle line, for
/// a stroke `width` wide. The edge is ragged (two scales of noise, as wax catches the paper's
/// tooth) and the inside is streaked along the stroke (`along`, in points), with gaps where the
/// crayon skipped.
static float crayonStroke(float away, float width, float2 point, float along, float across) {
    float rough = (pageNoise(point * 0.45f) - 0.5f) * 3.2f + (pageNoise(point * 1.4f) - 0.5f) * 1.3f;
    float cover = 1.0f - smoothstep(width * 0.5f - 0.6f, width * 0.5f + 0.6f, away + rough);
    float streak = pageNoise(float2(along * 0.07f, across * 0.85f));
    float tooth = pageNoise(point * 2.3f);
    return cover * mix(0.35f, 1.0f, smoothstep(0.22f, 0.7f, streak)) * mix(0.75f, 1.0f, tooth);
}

// MARK: - Rings

/// Crayon rings rippling out from behind the tray, where the words land: wobbly, hand-drawn
/// rings, one in four of them a dotted line instead (like the tray's dotted blanks), its dots
/// marching slowly round. A new ring every 7 s. `ink` is the rings' color and `inkStrength` how
/// much of it covers the page; `dots` and `dotStrength` the same for the dotted rings.
[[ stitchable ]] half4 pageRings(float2 position, half4 color, float2 size, float time,
                                 half4 ink, float inkStrength, half4 dots, float dotStrength) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;
    float2 center = float2(196.5f, size.y / unit * 0.43f);
    float2 d = point - center;
    float radius = length(d);
    // Measured from straight left. The seam where it jumps round sits behind the tray for the
    // small rings and off screen for the big ones.
    float angle = atan2(d.y, d.x);

    // Out of round like a hand-drawn ring, more so further out, the wobble drifting slowly.
    float drift = time * 0.06f;
    float wobble = 1.0f + 0.045f * sin(3.0f * angle + 1.3f + drift) + 0.025f * sin(5.0f * angle - 0.6f - drift);
    float r = radius * wobble + 12.0f * (pageNoise(point * 0.011f) - 0.5f);

    float spacing = 46.0f;
    float flow = time / 7.0f;
    float phase = r / spacing - flow;
    float index = floor(phase);
    float away = abs(phase - index - 0.5f) * spacing;
    // Distance along the ring, measured on its middle line so dots stay round.
    float along = angle * (index + 0.5f + flow) * spacing;

    float3 rgb = pageRGB(color);
    // Every fourth ring is dotted; the others are crayon.
    float which = index - 4.0f * floor(index * 0.25f);
    if (which < 0.5f) {
        float pitch = 11.0f;
        float slot = fract((along + time * 7.0f) / pitch) - 0.5f;
        float spot = 1.0f - smoothstep(2.0f, 2.7f, length(float2(slot * pitch, away)));
        rgb = mix(rgb, pageRGB(dots), spot * dotStrength);
    } else {
        float stroke = crayonStroke(away, 15.0f, point, along, r);
        rgb = mix(rgb, pageRGB(ink), stroke * inkStrength);
    }
    rgb = pageGrain(rgb, position, 0.07f);
    return pagePixel(rgb, color);
}

// MARK: - Lanes

/// Where a point sits against one straight piece of the lanes' route, from `start` (a point on
/// the route's middle line) heading along `direction` for `span` points: `x` is how far it is
/// to the side (to the right of the heading is positive), `y` how far along the whole route.
/// Off the piece's ends, `x` is far away.
static float2 laneStraight(float2 point, float2 start, float2 direction, float span, float before) {
    float2 rel = point - start;
    float t = dot(rel, direction);
    if (t < 0.0f || t > span) {
        return float2(100000.0f, 0.0f);
    }
    return float2(direction.x * rel.y - direction.y * rel.x, before + t);
}

/// The same for a quarter-circle bend round `center`, starting at angle `from` and turning by
/// `sweep` radians. `inside` is +1 when the bend's centre is on the positive side, -1 if not.
static float2 laneBend(float2 point, float2 center, float radius, float from, float sweep, float inside, float before) {
    float2 rel = point - center;
    float turned = atan2(rel.y, rel.x) - from;
    turned = turned - 2.0f * M_PI_F * floor((turned + M_PI_F) / (2.0f * M_PI_F));
    float share = turned / sweep;
    if (share < 0.0f || share > 1.0f) {
        return float2(100000.0f, 0.0f);
    }
    return float2(inside * (radius - length(rel)), before + share * abs(sweep) * radius);
}

/// The nearer of two route pieces.
static float2 laneNearer(float2 a, float2 b) {
    return abs(a.x) < abs(b.x) ? a : b;
}

/// A bundle of four lanes running round the page like a line on a transit map, with rounded
/// bends: in along the top above the title, down the right behind the prompt and the tray, left
/// across the board under the feedback line, and down into the pile. The lanes take turns in
/// two tints (`laneA`, `laneB`, each with its strength). A dashed line runs down the middle of
/// the second lane, its dashes marching along the route, the way the words travel.
[[ stitchable ]] half4 pageLanes(float2 position, half4 color, float2 size, float time,
                                 half4 laneA, float strengthA, half4 laneB, float strengthB,
                                 half4 dashes, float dashStrength) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;
    float height = size.y / unit;

    float bend = 58.0f;
    float top = 28.0f;
    float right = 318.0f;
    float across = height * 0.62f;
    float left = 84.0f;

    // The route's pieces, each starting where the last one ends.
    float run1 = right - bend + 60.0f;
    float arc = bend * M_PI_F * 0.5f;
    float run2 = across - top - 2.0f * bend;
    float run3 = right - left - 2.0f * bend;
    float2 hit = laneStraight(point, float2(-60.0f, top), float2(1.0f, 0.0f), run1, 0.0f);
    hit = laneNearer(hit, laneBend(point, float2(right - bend, top + bend), bend, -0.5f * M_PI_F, 0.5f * M_PI_F, 1.0f, run1));
    hit = laneNearer(hit, laneStraight(point, float2(right, top + bend), float2(0.0f, 1.0f), run2, run1 + arc));
    hit = laneNearer(hit, laneBend(point, float2(right - bend, across - bend), bend, 0.0f, 0.5f * M_PI_F, 1.0f, run1 + arc + run2));
    hit = laneNearer(hit, laneStraight(point, float2(right - bend, across), float2(-1.0f, 0.0f), run3, run1 + 2.0f * arc + run2));
    hit = laneNearer(hit, laneBend(point, float2(left + bend, across + bend), bend, -0.5f * M_PI_F, -0.5f * M_PI_F, -1.0f, run1 + 2.0f * arc + run2 + run3));
    hit = laneNearer(hit, laneStraight(point, float2(left, across + bend), float2(0.0f, 1.0f), height, run1 + 3.0f * arc + run2 + run3));

    // Four lanes 16 wide with 5 between them, across the route's middle line.
    float laneWidth = 16.0f;
    float pitch = 21.0f;
    float bundle = 4.0f * laneWidth + 3.0f * 5.0f;
    float slot = (hit.x + bundle * 0.5f) / pitch;
    float lane = floor(slot);
    float within = (slot - lane) * pitch;
    float edge = min(within, laneWidth - within);
    float cover = (lane >= 0.0f && lane <= 3.0f) ? smoothstep(-0.5f, 0.5f, edge) : 0.0f;
    // Ink laid down a little unevenly, as in a print.
    cover *= mix(0.82f, 1.0f, pageNoise(point * 0.3f));

    float3 rgb = pageRGB(color);
    float odd = lane - 2.0f * floor(lane * 0.5f);
    float3 tint = odd < 0.5f ? pageRGB(laneA) : pageRGB(laneB);
    rgb = mix(rgb, tint, cover * (odd < 0.5f ? strengthA : strengthB));

    // The dashes: 9 long and 3 wide with round ends, every 19, marching 14 points a second.
    if (lane > 0.5f && lane < 1.5f) {
        float every = 19.0f;
        float u = (fract((hit.y - time * 14.0f) / every) - 0.5f) * every;
        float v = within - laneWidth * 0.5f;
        float gap = length(float2(max(abs(u) - 3.0f, 0.0f), v));
        float dash = 1.0f - smoothstep(1.2f, 1.9f, gap);
        rgb = mix(rgb, pageRGB(dashes), dash * dashStrength);
    }
    rgb = pageGrain(rgb, position, 0.07f);
    return pagePixel(rgb, color);
}

// MARK: - Swoop

/// Big swooping bands sweeping up from the bottom left, as if painted with a spray can: each
/// band's inner side mists in out of grain, its outer edge is crisp with a soft light rim, and a
/// dashed line rides just inside one of every three. The bands drift outward, one every 12 s.
/// `band` is the bands' color, `rim` the light along their edges, `dashes` the dashed line's,
/// each with its strength.
[[ stitchable ]] half4 pageSwoop(float2 position, half4 color, float2 size, float time,
                                 half4 band, float bandStrength, half4 rim, float rimStrength,
                                 half4 dashes, float dashStrength) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;
    float height = size.y / unit;
    float2 center = float2(-240.0f, height + 300.0f);
    float2 d = point - center;
    float r = length(d) + 26.0f * (pageNoise(point * 0.006f) - 0.5f);
    float angle = atan2(d.y, d.x);

    float spacing = 170.0f;
    float flow = time / 12.0f;
    float phase = r / spacing - flow;
    float index = floor(phase);
    float f = phase - index;
    // The band fills the outer 46% of each step. Inside it, `into` runs 0 at its misty inner
    // side to 1 at its crisp outer edge.
    float share = 0.46f;
    float into = (f - (1.0f - share)) / share;

    float3 rgb = pageRGB(color);
    if (into > 0.0f) {
        float mist = smoothstep(0.0f, 0.55f, into);
        // Sprayed: the mist breaks up into grain rather than fading smoothly.
        float speck = pageHash(floor(position * 2.0f) + float2(index * 7.0f, 3.0f));
        float sprayed = mix(mist, step(speck, mist), 0.55f);
        rgb = mix(rgb, pageRGB(band), sprayed * bandStrength);
    }
    // The crisp edge, with light just outside it.
    float edgeAway = (1.0f - f) * spacing;
    float outside = f * spacing;
    float glow = exp(-outside / 5.0f) * (f < 0.5f ? 1.0f : 0.0f);
    rgb = mix(rgb, pageRGB(rim), glow * rimStrength);

    // One band in three carries a dashed line 16 inside its edge, marching along it.
    float which = index - 3.0f * floor(index / 3.0f);
    if (which < 0.5f && into > 0.0f) {
        float ringRadius = (index + 1.0f + flow) * spacing - 16.0f;
        float along = angle * ringRadius;
        float every = 22.0f;
        float u = (fract((along + time * 10.0f) / every) - 0.5f) * every;
        float v = edgeAway - 16.0f;
        float gap = length(float2(max(abs(u) - 4.5f, 0.0f), v));
        float dash = 1.0f - smoothstep(1.3f, 2.0f, gap);
        rgb = mix(rgb, pageRGB(dashes), dash * dashStrength);
    }
    rgb = pageGrain(rgb, position, 0.08f);
    return pagePixel(rgb, color);
}
