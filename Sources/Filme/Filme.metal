#include <metal_stdlib>
using namespace metal;

// Liga o núcleo (Nucleo.h) ao Metal. Os visuais em si estão todos em Nucleo.h.
typedef float2 vec2;
typedef float3 vec3;
typedef float4 vec4;
constexpr sampler kLiso(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
constexpr sampler kPonto(coord::normalized, address::clamp_to_edge, filter::nearest, mip_filter::nearest);
#define FN static
#define TEX texture2d<float>
#define PAR(p) constant float *p
#define LOD(t, u, l) (t).sample(kLiso, (u), level(l))
#define PTO(t, u, l) (t).sample(kPonto, (u), level(l))
#include "Nucleo.h"

struct Passagem {
    float4 position [[position]];
    float2 uv;
};

vertex Passagem camarimVertice(uint id [[vertex_id]], constant float2 &escala [[buffer(0)]]) {
    float2 q = float2(float(id & 1), float(id >> 1));
    Passagem o;
    o.position = float4((q * 2.0 - 1.0) * float2(1.0, -1.0) * escala, 0.0, 1.0);
    o.uv = q;
    return o;
}

fragment float4 camarimSinal(Passagem in [[stage_in]], texture2d<float> a [[texture(0)]], constant float *p [[buffer(0)]]) {
    return passoSinal(a, in.uv, p);
}
fragment float4 camarimTempo(Passagem in [[stage_in]], texture2d<float> a [[texture(0)]], texture2d<float> b [[texture(1)]], constant float *p [[buffer(0)]]) {
    return passoTempo(a, b, in.uv, p);
}
fragment float4 camarimFita(Passagem in [[stage_in]], texture2d<float> a [[texture(0)]], texture2d<float> b [[texture(1)]], texture2d<float> d [[texture(2)]], constant float *p [[buffer(0)]]) {
    return passoFita(a, b, d, in.uv, p);
}
fragment float4 camarimTela(Passagem in [[stage_in]], texture2d<float> a [[texture(0)]]) {
    return float4(a.sample(kLiso, in.uv).rgb, 1.0);
}
