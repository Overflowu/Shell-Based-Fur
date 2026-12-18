using System.Collections.Generic;
using UnityEngine;
using UnityEngine.Rendering;

namespace Aperture.Fur.Runtime
{
    /// <summary>
    /// 毛发对象层数均衡器
    /// 用期望层数和最大Overdraw控制毛发层数
    /// </summary>
    public static class FurLayerBalancer
    {
        /// <summary>
        /// 毛发质量(预期层数的系数)
        /// </summary>
        private static float s_FurQuality = 0.4f;

        /// <summary>
        /// 用于毛发物体的总预估Overdraw限制
        /// </summary>
        private static float s_MaxOverdraw = 5.0f;

        /// <summary>
        /// 单物体最大毛发层数上限，避免极端贴脸时实例数暴涨
        /// </summary>
        private static int s_MaxLayerCount = 64;

        /// <summary>
        /// 每个相机下统计的总预估Overdraw
        /// </summary>
        private static Dictionary<Camera, float> s_Camera2EstimatedOverdraw = new Dictionary<Camera, float>();

        /// <summary>
        /// 每个相机的视锥体平面缓存（复用数组避免每帧GCAlloc）
        /// </summary>
        private static Dictionary<Camera, Plane[]> s_Camera2FrustumPlanes = new Dictionary<Camera, Plane[]>();

        /// <summary>
        /// 需要处理的对象
        /// </summary>
        private static List<IQuantifiableOverdraw> s_QuantifiableOverdrawObjects = new List<IQuantifiableOverdraw>();

        static FurLayerBalancer()
        {
            s_Camera2EstimatedOverdraw.Clear();
            s_Camera2FrustumPlanes.Clear();
            s_QuantifiableOverdrawObjects.Clear();

            RenderPipelineManager.beginFrameRendering += OnBeginFrameRendering;
        }

        private static void OnBeginFrameRendering(ScriptableRenderContext scriptableRenderContext, Camera[] cameras)
        {
            s_Camera2EstimatedOverdraw.Clear();

            for (int i = 0; i < cameras.Length; i++)
            {
                Camera camera = cameras[i];
                if (!s_Camera2FrustumPlanes.TryGetValue(camera, out Plane[] planes))
                {
                    planes = new Plane[6];
                    s_Camera2FrustumPlanes[camera] = planes;
                }
                GeometryUtility.CalculateFrustumPlanes(camera, planes);

                CalcEstimatedOverdraw(camera);
            }
        }

        /// <summary>
        /// 判断指定包围盒是否位于当前相机视锥体内
        /// </summary>
        public static bool IsVisibleInCamera(Camera camera, Bounds bounds, int layer)
        {
            if (camera == null || (camera.cullingMask & (1 << layer)) == 0)
            {
                return false;
            }

            if (s_Camera2FrustumPlanes.TryGetValue(camera, out Plane[] planes))
            {
                return GeometryUtility.TestPlanesAABB(planes, bounds);
            }

            return true;
        }

        /// <summary>
        /// 设置毛发的预期质量，如果需要的话
        /// </summary>
        /// <param name="quality"></param>
        public static void SetFurQuality(FurQuality quality)
        {
            s_FurQuality = 0.2f + 0.1f * (int)quality;
        }

        /// <summary>
        /// 按全屏幕像素数总数作为单位的Overdraw量化，即一屏幕像素就是 Overdraw = 1.0
        /// </summary>
        /// <param name="overdraw"></param>
        public static void SetMaxOverdraw(float overdraw)
        {
            s_MaxOverdraw = Mathf.Max(0.0f, overdraw);
        }

        /// <summary>
        /// 设置单个毛发物体允许的最大壳层数上限
        /// </summary>
        /// <param name="maxLayerCount"></param>
        public static void SetMaxLayerCount(int maxLayerCount)
        {
            s_MaxLayerCount = Mathf.Max(1, maxLayerCount);
        }

        /// <summary>
        /// 计算指定摄像机当前帧所有毛发物体累积的估计屏幕占比
        /// </summary>
        /// <param name="camera"></param>
        private static void CalcEstimatedOverdraw(Camera camera)
        {
            float overdraw = 0.0f;

            for(int i = 0; i < s_QuantifiableOverdrawObjects.Count; i++)
            {
                IQuantifiableOverdraw quantifiableOverdraw = s_QuantifiableOverdrawObjects[i];
                float relativeHeight = quantifiableOverdraw.GetRelativeHeight(camera);
                if (relativeHeight <= 0.0f)
                {
                    continue;
                }

                float relativeWidth = relativeHeight / camera.aspect;
                //预期层数
                float expectedLayerCount = quantifiableOverdraw.GetExpectedLayerCount(camera, relativeHeight, s_FurQuality, s_MaxLayerCount);
                //屏占比
                float screenOccupancy = Mathf.Min(1.0f, relativeHeight) * Mathf.Min(1.0f, relativeWidth);
                overdraw += screenOccupancy * expectedLayerCount;
            }
            s_Camera2EstimatedOverdraw[camera] = overdraw;
        }

        /// <summary>
        /// 获取平衡后的毛发层数
        /// </summary>
        /// <param name="camera"></param>
        /// <param name="quantifiableOverdraw"></param>
        /// <returns></returns>
        public static int GetBalancedLayerCount(Camera camera, IQuantifiableOverdraw quantifiableOverdraw)
        {
            if(s_Camera2EstimatedOverdraw.TryGetValue(camera, out float currentOverdraw))
            {
                float relativeHeight = quantifiableOverdraw.GetRelativeHeight(camera);
                if (relativeHeight <= 0.0f)
                {
                    return 0;
                }

                float expectedLayerCount = quantifiableOverdraw.GetExpectedLayerCount(camera, relativeHeight, s_FurQuality, s_MaxLayerCount);

                float balancedRate = Mathf.Min(1.0f, currentOverdraw > 0 ? (s_MaxOverdraw / currentOverdraw) : 1.0f);
                return Mathf.FloorToInt(balancedRate * expectedLayerCount);
            }
            return 0;
        }

        public static void Register(IQuantifiableOverdraw quantifiableOverdraw)
        {
            s_QuantifiableOverdrawObjects.Add(quantifiableOverdraw);
        }

        public static void Unregister(IQuantifiableOverdraw quantifiableOverdraw)
        {
            s_QuantifiableOverdrawObjects.Remove(quantifiableOverdraw);
        }
    }
}
