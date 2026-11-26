using System;
using System.IO;
using System.Reflection;
using System.Text;
using System.Collections.Generic;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

// Recipe probe and batch bake using the same pipeline as HsRender.
public static class HsAuditBatch
{
    [Serializable] public class Job { public string name; public string recipe; public string output; public string[] textureNames; public string textureOutput; }
    [Serializable] public class Jobs { public Job[] jobs; }
    public static void Run()
    {
        var args = Environment.GetCommandLineArgs();
        var index = Array.IndexOf(args, "-hsa-jobs");
        var jobs = JsonUtility.FromJson<Jobs>(File.ReadAllText(args[index + 1]));
        var log = (StringBuilder)typeof(HsRender).GetField("log", BindingFlags.Static | BindingFlags.NonPublic).GetValue(null);
        HsRender.EnsureTimeFeature();
        int failed = 0;
        var loaded = new HashSet<string>();
        bool probe = Array.IndexOf(args, "-hsr-mode") >= 0 && args[Array.IndexOf(args, "-hsr-mode") + 1] == "probe";
        foreach (var job in jobs.jobs)
        {
            if (File.Exists(Path.Combine(job.output, "complete.txt"))) continue;
            Directory.CreateDirectory(job.output);
            EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
            log.Clear();
            try
            {
                var recipe = JsonUtility.FromJson<HsRender.Recipe>(File.ReadAllText(job.recipe));
                var space = recipe.space == "gamma" ? ColorSpace.Gamma : ColorSpace.Linear;
                if (PlayerSettings.colorSpace != space) PlayerSettings.colorSpace = space;
                foreach (var line in File.ReadAllLines(Path.Combine(Path.GetDirectoryName(job.recipe), recipe.deps)))
                {
                    if (!line.StartsWith("bundle ")) continue;
                    var bundleName = line.Substring(7).Trim();
                    if (loaded.Contains(bundleName)) continue;
                    var bundle = AssetBundle.LoadFromFile(Path.Combine(args[Array.IndexOf(args,"-hsr-win")+1], bundleName));
                    if (bundle == null) throw new Exception("Bundle failed: " + bundleName);
                    loaded.Add(bundleName); HsRender.Bundles.Add(bundle);
                }
                if (probe)
                {
                    // Probe original material names; no texture substitution or baking.
                    var inspect = typeof(HsRender).GetMethod("Probe",BindingFlags.Static|BindingFlags.NonPublic);
                    foreach (var layer in recipe.layers)
                    {
                        var live = HsRender.Spawn(layer);
                        if (live == null) throw new Exception("Spawn failed");
                        inspect.Invoke(null,new object[]{live,job.output});
                        if (job.textureNames != null) ExportTextures(live.root, job);
                    }
                }
                else
                {
                    var lives = new List<HsRender.Live>();
                    foreach (var layer in recipe.layers)
                    {
                        var live = HsRender.Spawn(layer);
                        if (live == null) throw new Exception("Spawn failed");
                        // Each job owns its materials, so swapping a miniature never
                        // changes a cached bundle's materials for the next card.
                        foreach (var renderer in live.root.GetComponentsInChildren<Renderer>(true))
                        {
                            var originals = renderer.sharedMaterials;
                            var copies = new Material[originals.Length];
                            for (int i=0;i<copies.Length;i++) copies[i]=originals[i] ? new Material(originals[i]) : null;
                            renderer.sharedMaterials=copies;
                        }
                        lives.Add(live);
                    }
                    typeof(HsRender).GetMethod("SwapTextures",BindingFlags.Static|BindingFlags.NonPublic).Invoke(null,new object[]{recipe,Path.GetDirectoryName(job.recipe),lives});
                    var cam=HsRender.MakeCamera();
                    typeof(HsRender).GetMethod("Bake",BindingFlags.Static|BindingFlags.NonPublic).Invoke(null,new object[]{recipe,lives,cam,job.output});
                }
                var text = log.ToString();
                if (text.Contains("prefab not found") || text.Contains("ERROR")) throw new Exception(text);
                File.WriteAllText(Path.Combine(job.output, "complete.txt"), job.name);
                Debug.Log("[audit] COMPLETE " + job.name);
            }
            catch (Exception e) { failed++; File.WriteAllText(Path.Combine(job.output, "error.txt"), e.ToString()); Debug.LogError("[audit] FAILED " + job.name + " " + e); }
            finally
            {
                File.WriteAllText(Path.Combine(job.output, "hsr_log.txt"), log.ToString());
                EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
                EditorUtility.UnloadUnusedAssetsImmediate();
                GC.Collect();
            }
        }
        foreach (var bundle in HsRender.Bundles) bundle.Unload(true);
        HsRender.Bundles.Clear();
        Debug.Log("[audit] FINISHED failed=" + failed);
    }

    static void ExportTextures(GameObject root, Job job)
    {
        Directory.CreateDirectory(job.textureOutput);
        var wanted = new HashSet<string>(job.textureNames);
        foreach (var renderer in root.GetComponentsInChildren<Renderer>(true))
        foreach (var material in renderer.sharedMaterials)
        {
            if (material == null) continue;
            foreach (var prop in material.GetTexturePropertyNames())
            {
                var texture = material.GetTexture(prop);
                if (texture == null || !wanted.Contains(texture.name)) continue;
                var safe = texture.name;
                foreach (var c in Path.GetInvalidFileNameChars()) safe = safe.Replace(c,'_');
                var path = Path.Combine(job.textureOutput,safe+".png");
                if (File.Exists(path)) continue;
                var width = Math.Min(512,texture.width);
                var height = Math.Max(1,texture.height*width/texture.width);
                var target = RenderTexture.GetTemporary(width,height,0,RenderTextureFormat.ARGB32);
                var previous = RenderTexture.active;
                Graphics.Blit(texture,target);
                RenderTexture.active=target;
                var copy = new Texture2D(width,height,TextureFormat.RGBA32,false);
                copy.ReadPixels(new Rect(0,0,width,height),0,0); copy.Apply();
                File.WriteAllBytes(path,copy.EncodeToPNG());
                UnityEngine.Object.DestroyImmediate(copy);
                RenderTexture.active=previous; RenderTexture.ReleaseTemporary(target);
            }
        }
    }
}
