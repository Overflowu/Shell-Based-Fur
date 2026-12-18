#ifndef SHELL_BASED_FUR_PASS_INCLUDED
#define SHELL_BASED_FUR_PASS_INCLUDED

#include "Packages/com.unity.render-pipelines.universal/ShaderLibrary/Core.hlsl"
#include "FurLighting.hlsl"
#if defined(_FUR_PROCEDURAL_SKINNED)
    #include "Procedural.hlsl"
#endif

TEXTURE2D(_BaseMap);
SAMPLER(sampler_BaseMap);
half4 _BaseMap_ST;
TEXTURE2D(_FurPatternMap);
SAMPLER(sampler_FurPatternMap);

half4 _BaseColor;
half4 _SpecularColor;
half _Smoothness;
half _FurLength;
half _LayerCount;
half _FurPatterScale;
half4 _BaseMove;
half _Occlusion;
half _Thickness;

float4x4 _ObjectToWorld;
float4x4 _WorldToObject;

void SetupFurMatrices()
{
    unity_ObjectToWorld = _ObjectToWorld;
    unity_WorldToObject = _WorldToObject;
}

struct Attributes
{
#if defined(_FUR_PROCEDURAL_SKINNED)
    uint vertexID       : SV_VertexID;
    uint instanceID     : SV_InstanceID;
#else
    float4 positionOS   : POSITION;
    float4 normal       : NORMAL;
    half4 color         : COLOR;
    float2 texcoord     : TEXCOORD0;
    uint instanceID     : SV_InstanceID;
#endif
};

struct Varyings
{
    float4 positionCS               : SV_POSITION;
    float3 normalWS                 : NORMAL;
    real2 uv                        : TEXCOORD0;
    float3 mixData                  : TEXCOORD1; // x=layer, y=Thickness threshold, z=smoothness(exp2)
    float3 positionWS               : TEXCOORD2;
#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    float4 shadowCoord              : TEXCOORD3;
#endif
    half fogCoord                   : TEXCOORD4;
#ifdef _ADDITIONAL_LIGHTS_VERTEX
    half4 fogFactorAndVertexLight   : TEXCOORD5; // x: fogFactor, yzw: vertex light
#else
    half fogFactor                  : TEXCOORD6;
#endif
};

Varyings LitPassVertex(Attributes input)
{
    SetupFurMatrices();
    Varyings output = (Varyings)0;

#if defined(_FUR_PROCEDURAL_SKINNED)
    float3 positionOS = GetVertexData_Position(input.vertexID);
    half3 normalOS = GetVertexData_Normal(input.vertexID);
    real2 uv = GetVertexData_TexCoord0(input.vertexID);
    half4 color = GetVertexData_Color(input.vertexID);
#else
    float3 positionOS = input.positionOS.xyz;
    half3 normalOS = input.normal.xyz;
    real2 uv = input.texcoord;
    half4 color = input.color;
#endif

    output.mixData.x = (input.instanceID + 1.0) / (_LayerCount + 1.0);
    output.mixData.y = pow(saturate(output.mixData.x), _Thickness);
    output.mixData.z = exp2(10 * _Smoothness + 1);
    output.normalWS = TransformObjectToWorldNormal(normalOS.xyz);

    half moveFactor = output.mixData.x;
    half3 dir = normalize(normalOS.xyz + color.rgb * _BaseMove.xyz * moveFactor);
    half distance = output.mixData.x * _FurLength * max(color.a, 0.01);
    float3 positionWS = mul(unity_ObjectToWorld, float4(positionOS + dir * distance, 1.0)).xyz;

    output.positionCS = TransformWorldToHClip(positionWS);
    output.uv = uv;
    output.positionWS = positionWS;

#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    output.shadowCoord = TransformWorldToShadowCoord(output.positionWS);
#endif

#if defined(_FOG_FRAGMENT)
    half fogFactor = 0;
#else
    half fogFactor = ComputeFogFactor(output.positionCS.z);
#endif

#ifdef _ADDITIONAL_LIGHTS_VERTEX
    half3 vertexLight = VertexLighting(output.positionWS, output.normalWS);
    output.fogFactorAndVertexLight = half4(fogFactor, vertexLight);
#else
    output.fogFactor = fogFactor;
#endif

    return output;
}

half4 LitPassFragment(Varyings input) : SV_Target
{
    float4 shadowCoords = float4(0, 0, 0, 0);
#if defined(REQUIRES_VERTEX_SHADOW_COORD_INTERPOLATOR)
    shadowCoords = input.shadowCoord;
#elif defined(MAIN_LIGHT_CALCULATE_SHADOWS)
    shadowCoords = TransformWorldToShadowCoord(input.positionWS);
#endif
    Light light = GetMainLight(shadowCoords);

    half3 baseColor = SAMPLE_TEXTURE2D(_BaseMap, sampler_BaseMap, input.uv * _BaseMap_ST.xy + _BaseMap_ST.zw).rgb * _BaseColor.rgb;
    half fur = SAMPLE_TEXTURE2D(_FurPatternMap, sampler_FurPatternMap, input.uv * _FurPatterScale).r;
    half AO = saturate(lerp(1.0, input.mixData.x + 0.2, _Occlusion));
    half shadow = light.shadowAttenuation * AO;
    half3 vertexLighting = 0.0;

#ifdef _ADDITIONAL_LIGHTS_VERTEX
    input.fogCoord = InitializeInputDataFog(float4(input.positionWS, 1.0), input.fogFactorAndVertexLight.x);
    vertexLighting = input.fogFactorAndVertexLight.yzw;
#else
    input.fogCoord = InitializeInputDataFog(float4(input.positionWS, 1.0), input.fogFactor);
    vertexLighting = half3(0, 0, 0);
#endif

    FurSurfaceData furSurfaceData;
    InitializeFurSurfaceData(furSurfaceData, baseColor, _SpecularColor, input.mixData.z, light, fur, AO, shadow, vertexLighting);
    half3 final = FurLighting(furSurfaceData, input.normalWS, input.positionWS);
    final = MixFog(final, input.fogCoord);
    half alpha = saturate(fur - input.mixData.y);
    return half4(final, alpha);
}

#endif
