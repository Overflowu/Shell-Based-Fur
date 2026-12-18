Shader "Aperture/ProceduralShellBasedFur"
{
    Properties
    {
        [MainTexture]_BaseMap("Base Color", 2D) = "white" {}
        _BaseColor("Color", Color) = (1,1,1,1)
        _SpecularColor("Specular Color", Color) = (1,1,1,1)
        _Smoothness("Smoothness", Range(0.0, 1.0)) = 0.2
        [NoScaleOffset]_FurPatternMap("Fur Pattern", 2D) = "white" {}
        _FurPatterScale("Fur Pattern Scale", Float) = 20.0
        _FurLength("Fur Length", Range(0.0, 1.0)) = 0.05
        _Thickness("Fur Thickness", Float) = 1.0
        _BaseMove("Fur Orientation", Vector) = (1.0, 1.0, 1.0, 1.0)
        _Occlusion("Occlusion", Range(0.0, 1.0)) = 0.0


        [Enum(None, 0, Front, 1, Back, 2)]_Cull("CullMode", float) = 2.0
        [Enum(Off, 0, On, 1)]_ZWrite ("ZWrite", float) = 0
    }
    SubShader
    {
        Tags
        {
            "RenderType" = "Opaque"
            "Queue" = "Transparent"
            "RenderPipeline" = "UniversalPipeline"
            "UniversalMaterialType" = "Lit"
            "IgnoreProjector" = "True"
            "ShaderModel" = "4.5"
        }
        LOD 300

        Pass
        {
            Name "ForwardLit"
            Tags{"LightMode" = "UniversalForward"}

            Cull[_Cull]
            ZWrite[_ZWrite]
            Blend SrcAlpha OneMinusSrcAlpha

            HLSLPROGRAM

            #define _FUR_PROCEDURAL_SKINNED

            #pragma target 4.5
            #pragma vertex LitPassVertex
            #pragma fragment LitPassFragment

            // -------------------------------------
            // Universal Pipeline keywords
            #pragma multi_compile _ _MAIN_LIGHT_SHADOWS _MAIN_LIGHT_SHADOWS_CASCADE _MAIN_LIGHT_SHADOWS_SCREEN
            #pragma multi_compile _ _ADDITIONAL_LIGHTS_VERTEX _ADDITIONAL_LIGHTS
            #pragma multi_compile_fragment _ _SHADOWS_SOFT

            // -------------------------------------
            // Unity defined keywords
            #pragma multi_compile_fog

            #include "Includes/ShellBasedFurPass.hlsl"

            ENDHLSL
        }
    }
}
