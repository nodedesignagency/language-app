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

// MARK: - Weave

/// Paints one lilac thread over `rgb` at a point `away` points from its middle line: a broad
/// pale-ice band, a strip of page, and a thin pale-lilac band either side, 48 across in all.
/// `wax` is the crayon's unevenness.
static float3 threadPaint(float3 rgb, float away, float wax, half4 ice, float iceStrength,
                          half4 mist, float mistStrength) {
    float band = 1.0f - smoothstep(12.4f, 13.6f, away);
    float side = (1.0f - smoothstep(23.4f, 24.6f, away)) * smoothstep(16.4f, 17.6f, away);
    rgb = mix(rgb, pageRGB(mist), side * mistStrength * wax);
    return mix(rgb, pageRGB(ice), band * iceStrength * wax);
}

/// Where the top thread passes over: a thin edge of the page round it, cut into the one below.
static float3 threadGap(float3 rgb, float away, float3 field) {
    return mix(rgb, field, 1.0f - smoothstep(26.5f, 27.7f, away));
}

/// Threads woven loosely across the page, as a sentence gets woven together word by word: three
/// running down and four across, each the lilac look's band (pale ice between thin pale lilac,
/// ragged crayon edges), passing over and under each other in turn like a basket weave. Every
/// thread waves gently and slowly, as if the weave breathed. Nothing reads as a road: no
/// dashes, and the crossings interlace.
[[ stitchable ]] half4 pageWeave(float2 position, half4 color, float2 size, float time,
                                 half4 ice, float iceStrength, half4 mist, float mistStrength) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;
    float height = size.y / unit;
    float rough = (pageNoise(point * 0.42f) - 0.5f) * 2.6f + (pageNoise(point * 1.35f) - 0.5f) * 1.1f;
    float wax = mix(0.86f, 1.0f, pageNoise(point * 0.35f));
    float3 field = pageRGB(color);

    // The nearest thread running down (three, a third of the width apart)...
    float downAway = 100000.0f;
    float down = 0.0f;
    for (int i = 0; i < 3; i++) {
        float middle = 393.0f * (float(i) + 0.5f) / 3.0f + 10.0f * sin(point.y * 0.018f + float(i) * 1.9f + time * 0.5f);
        float slope = 10.0f * 0.018f * cos(point.y * 0.018f + float(i) * 1.9f + time * 0.5f);
        float away = abs(point.x - middle) / sqrt(1.0f + slope * slope);
        if (away < downAway) {
            downAway = away;
            down = float(i);
        }
    }
    // ...and across (four, spread down the screen).
    float acrossAway = 100000.0f;
    float across = 0.0f;
    for (int j = 0; j < 4; j++) {
        float middle = height * (0.1f + 0.26f * float(j)) + 9.0f * sin(point.x * 0.02f + float(j) * 1.3f - time * 0.45f);
        float slope = 9.0f * 0.02f * cos(point.x * 0.02f + float(j) * 1.3f - time * 0.45f);
        float away = abs(point.y - middle) / sqrt(1.0f + slope * slope);
        if (away < acrossAway) {
            acrossAway = away;
            across = float(j);
        }
    }
    downAway += rough;
    acrossAway += rough;

    // Over and under in turn, like a checkerboard.
    float parity = down + across - 2.0f * floor((down + across) * 0.5f);
    bool downOnTop = parity < 0.5f;
    float topAway = downOnTop ? downAway : acrossAway;
    float belowAway = downOnTop ? acrossAway : downAway;

    float3 rgb = threadPaint(field, belowAway, wax, ice, iceStrength, mist, mistStrength);
    rgb = threadGap(rgb, topAway, field);
    rgb = threadPaint(rgb, topAway, wax, ice, iceStrength, mist, mistStrength);
    rgb = pageGrain(rgb, position, 0.07f);
    return pagePixel(rgb, color);
}

// MARK: - Braid

/// Two of the weave's threads braiding down the page, over and under in turn, flowing slowly
/// downward (a whole wave every 24 s): the first lilac look, without the dashes that made it
/// read as a road.
[[ stitchable ]] half4 pageBraid(float2 position, half4 color, float2 size, float time,
                                 half4 ice, float iceStrength, half4 mist, float mistStrength) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;

    // Each thread's middle line: x = 196.5 + 112 sin(θ), θ = ω y − drift (+ π for the second).
    float amplitude = 112.0f;
    float omega = 2.0f * M_PI_F / 520.0f;
    float drift = time * 2.0f * M_PI_F / 24.0f;
    float rough = (pageNoise(point * 0.42f) - 0.5f) * 2.8f + (pageNoise(point * 1.35f) - 0.5f) * 1.1f;
    float wax = mix(0.86f, 1.0f, pageNoise(point * 0.35f));
    float3 field = pageRGB(color);

    // They cross wherever sin θ = 0; between two crossings the same one stays on top.
    float theta0 = omega * point.y - drift + 0.6f;
    float crossing = floor(theta0 / M_PI_F);
    float firstOnTop = (crossing - 2.0f * floor(crossing * 0.5f)) < 0.5f ? 1.0f : 0.0f;

    float3 rgb = field;
    for (int pass = 0; pass < 2; pass++) {
        // The one underneath first.
        float which = (pass == 0) ? (1.0f - firstOnTop) : firstOnTop;
        float theta = theta0 + which * M_PI_F;
        float middle = 196.5f + amplitude * sin(theta);
        float slope = amplitude * omega * cos(theta);
        float away = abs((point.x - middle) / sqrt(1.0f + slope * slope)) + rough;
        if (pass == 1) {
            rgb = threadGap(rgb, away, field);
        }
        rgb = threadPaint(rgb, away, wax, ice, iceStrength, mist, mistStrength);
    }
    rgb = pageGrain(rgb, position, 0.07f);
    return pagePixel(rgb, color);
}

// MARK: - Garden

// The garden's flowers and leaves, back to front. Positions are points across a 393-wide
// screen and a share of the screen's height down it; the size is the flower's radius or the
// leaf's length. Kept out of the strip under the tray where the feedback line sits, and
// mostly to the edges, so the cards sit in a clearing. Round the sticker pile they only peek
// in from the sides and the bottom corners, so a sticker overlaps a petal here and there for
// depth but the pile never sits on a bed of flowers.
//   gardenSpots:  x, share down, size, kind (0 flower, 1 leaf, 2 flower with a face)
//   gardenLooks:  petals (flowers) or pointing angle in radians (leaves), fill ink, offset ink,
//                 fleck ink (inks: 0 tomato, 1 leaf green, 2 lavender, 3 marigold, 4 pink)
//   gardenMotion: turn speed (radians a second) or sway, phase, centre ink, unused
constant int gardenCount = 15;
constant float4 gardenSpots[15] = {
    float4(-6.0f, 0.02f, 120.0f, 1.0f),
    float4(75.0f, -0.01f, 80.0f, 1.0f),
    float4(18.0f, 0.115f, 58.0f, 0.0f),
    float4(395.0f, 0.17f, 110.0f, 1.0f),
    float4(378.0f, 0.075f, 70.0f, 0.0f),
    float4(318.0f, 0.015f, 30.0f, 0.0f),
    float4(-10.0f, 0.585f, 105.0f, 1.0f),
    float4(0.0f, 0.665f, 90.0f, 1.0f),
    float4(392.0f, 0.62f, 62.0f, 0.0f),
    float4(72.0f, 0.645f, 34.0f, 2.0f),
    float4(300.0f, 0.69f, 26.0f, 0.0f),
    float4(-14.0f, 0.8f, 95.0f, 1.0f),
    float4(407.0f, 0.79f, 90.0f, 1.0f),
    float4(-20.0f, 0.985f, 56.0f, 0.0f),
    float4(412.0f, 0.96f, 50.0f, 0.0f),
};
constant float4 gardenLooks[15] = {
    float4(0.55f, 1.0f, 2.0f, 3.0f),
    float4(1.9f, 1.0f, 3.0f, 3.0f),
    float4(6.0f, 0.0f, 3.0f, 4.0f),
    float4(2.6f, 1.0f, 3.0f, 3.0f),
    float4(5.0f, 2.0f, 0.0f, 4.0f),
    float4(5.0f, 3.0f, 0.0f, 0.0f),
    float4(0.3f, 1.0f, 3.0f, 3.0f),
    float4(-0.25f, 1.0f, 2.0f, 3.0f),
    float4(6.0f, 4.0f, 2.0f, 3.0f),
    float4(5.0f, 3.0f, 0.0f, 0.0f),
    float4(6.0f, 0.0f, 3.0f, 3.0f),
    float4(-0.45f, 1.0f, 2.0f, 3.0f),
    float4(3.55f, 1.0f, 3.0f, 3.0f),
    float4(6.0f, 2.0f, 0.0f, 4.0f),
    float4(5.0f, 0.0f, 3.0f, 4.0f),
};
constant float4 gardenMotion[15] = {
    float4(0.05f, 0.0f, 0.0f, 0.0f),
    float4(0.07f, 1.3f, 0.0f, 0.0f),
    float4(0.035f, 0.4f, 3.0f, 0.0f),
    float4(0.06f, 2.1f, 0.0f, 0.0f),
    float4(-0.03f, 1.1f, 3.0f, 0.0f),
    float4(0.05f, 2.5f, 0.0f, 0.0f),
    float4(0.06f, 0.7f, 0.0f, 0.0f),
    float4(0.05f, 3.3f, 0.0f, 0.0f),
    float4(-0.04f, 0.2f, 3.0f, 0.0f),
    float4(0.03f, 1.7f, 0.0f, 0.0f),
    float4(-0.05f, 2.9f, 3.0f, 0.0f),
    float4(0.04f, 0.9f, 0.0f, 0.0f),
    float4(0.06f, 1.9f, 0.0f, 0.0f),
    float4(0.03f, 0.5f, 3.0f, 0.0f),
    float4(-0.035f, 2.2f, 3.0f, 0.0f),
};

/// One of the garden's five inks.
static float3 gardenInk(float index, half4 tomato, half4 green, half4 lavender, half4 marigold, half4 pink) {
    if (index < 0.5f) {
        return pageRGB(tomato);
    }
    if (index < 1.5f) {
        return pageRGB(green);
    }
    if (index < 2.5f) {
        return pageRGB(lavender);
    }
    if (index < 3.5f) {
        return pageRGB(marigold);
    }
    return pageRGB(pink);
}

/// How far outside a flower's edge a point is (negative inside): fat rounded petals, `petals`
/// of them, turned by `spin`.
static float flowerEdge(float2 rel, float size, float petals, float spin) {
    float angle = atan2(rel.y, rel.x) + spin;
    float petal = pow(abs(cos(petals * angle * 0.5f)), 0.55f);
    return length(rel) - size * (0.4f + 0.6f * petal);
}

/// The same for a leaf `size` long growing from `rel`'s origin toward `angle`: pointed at the
/// tip, round at the base.
static float leafEdge(float2 rel, float size, float angle) {
    float c = cos(angle);
    float s = sin(angle);
    float u = rel.x * c + rel.y * s;
    float v = -rel.x * s + rel.y * c;
    float t = clamp(u / size, 0.0f, 1.0f);
    float width = size * 0.27f * pow(max(sin(M_PI_F * t), 0.0f), 0.75f);
    float beyond = max(-u, u - size);
    return max(abs(v) - width, beyond);
}

/// A tiny face, for the one flower that has one: two dot eyes and a smile, `radius` across.
static float gardenFace(float2 rel, float radius) {
    float eyeL = length(rel - float2(-0.34f * radius, -0.12f * radius)) - 0.13f * radius;
    float eyeR = length(rel - float2(0.34f * radius, -0.12f * radius)) - 0.13f * radius;
    float2 mouth = rel - float2(0.0f, -0.05f * radius);
    float smile = abs(length(mouth) - 0.42f * radius) - 0.07f * radius;
    smile = max(smile, -mouth.y + 0.18f * radius);
    float face = min(min(eyeL, eyeR), smile);
    return 1.0f - smoothstep(-0.5f, 0.5f, face);
}

/// Flowers and leaves printed in riso inks round the edges of a deep ink-blue page, as if cut
/// from a printed sheet: each shape has a ragged crayon edge, flecks of a second ink in it and a
/// few scratches through to the page, and sits on a copy of itself in a third ink, printed a
/// little off register. They turn and sway slowly; one small flower smiles.
[[ stitchable ]] half4 pageGarden(float2 position, half4 color, float2 size, float time,
                                  half4 tomato, half4 green, half4 lavender, half4 marigold,
                                  half4 pink, half4 faceInk) {
    float unit = size.x / 393.0f;
    float2 point = position / unit;
    float height = size.y / unit;
    float rough = (pageNoise(point * 0.45f) - 0.5f) * 3.0f + (pageNoise(point * 1.5f) - 0.5f) * 1.2f;
    float3 field = pageRGB(color);
    float3 rgb = field;
    float2 offRegister = float2(3.5f, 2.5f);

    for (int i = 0; i < gardenCount; i++) {
        float4 spot = gardenSpots[i];
        float4 looks = gardenLooks[i];
        float4 motion = gardenMotion[i];
        float2 center = float2(spot.x, spot.y * height);
        float2 rel = point - center;
        float reach = spot.z * (spot.w > 0.5f && spot.w < 1.5f ? 1.05f : 1.1f) + 8.0f;
        if (length(rel) > reach) {
            continue;
        }
        bool isLeaf = spot.w > 0.5f && spot.w < 1.5f;
        float edge = 0.0f;
        float offEdge = 0.0f;
        float spin = motion.y + time * motion.x;
        float breathe = spot.z * (1.0f + 0.02f * sin(time * 0.7f + motion.y));
        if (isLeaf) {
            float sway = looks.x + 0.07f * sin(time * 0.45f + motion.y);
            edge = leafEdge(rel, spot.z, sway);
            offEdge = leafEdge(rel - offRegister, spot.z, sway);
        } else {
            edge = flowerEdge(rel, breathe, looks.x, spin);
            offEdge = flowerEdge(rel - offRegister, breathe, looks.x, spin);
        }
        // The copy off register, then the shape itself.
        float offCover = 1.0f - smoothstep(-0.6f, 0.6f, offEdge + rough);
        rgb = mix(rgb, gardenInk(looks.z, tomato, green, lavender, marigold, pink), offCover * 0.95f);
        float cover = 1.0f - smoothstep(-0.6f, 0.6f, edge + rough);
        if (cover <= 0.0f) {
            continue;
        }

        // Flecks of the second ink, streaked along the leaf or out from the flower's middle,
        // and scratches where the page shows through.
        float r = length(rel);
        float angle = atan2(rel.y, rel.x);
        float2 streak = isLeaf ? float2(r * 0.07f, (angle - looks.x) * r * 0.3f) : float2(r * 0.12f, (angle + spin) * r * 0.16f);
        float fleck = smoothstep(0.74f, 0.79f, pageNoise(streak + float2(float(i) * 9.1f, 3.0f)));
        float scratch = smoothstep(0.86f, 0.9f, pageNoise(streak * 2.2f + float2(5.0f, float(i) * 4.3f)));
        float3 fill = gardenInk(looks.y, tomato, green, lavender, marigold, pink);
        fill = mix(fill, gardenInk(looks.w, tomato, green, lavender, marigold, pink), fleck);
        fill = mix(fill, field, scratch * 0.85f);
        rgb = mix(rgb, fill, cover);

        if (!isLeaf) {
            // The middle: a round of the centre ink, a little rough.
            float middle = r - breathe * 0.27f + rough * 0.6f;
            float disc = 1.0f - smoothstep(-0.6f, 0.6f, middle);
            rgb = mix(rgb, gardenInk(motion.z, tomato, green, lavender, marigold, pink), disc);
            if (spot.w > 1.5f) {
                rgb = mix(rgb, pageRGB(faceInk), gardenFace(rel, breathe * 0.27f) * disc);
            }
        }
    }
    rgb = pageGrain(rgb, position, 0.08f);
    return pagePixel(rgb, color);
}
