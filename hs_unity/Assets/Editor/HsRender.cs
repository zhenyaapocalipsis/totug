// Запекание эффектов Hearthstone в кадры для игры (Godot, HsPlay).
//
// Unity рисует оригинальные префабы HS из бандлов игры его же шейдерами, частицами и
// Timeline — с камеры доски HS. Кадр рисуется дважды, на чёрном и белом фоне: из пары
// восстанавливаются цвет (premultiplied) и непрозрачность, затем кадр уменьшается вчетверо
// (1920x1080 -> 480x270, среднее K x K; экран игры 960x540 — блок шейдера 2x2) и пишется PNG; рядом meta.json.
//
//   Unity.exe -batchmode -quit -projectPath hs_unity -executeMethod HsRender.Run
//     -hsr-win <Hearthstone/Data/Win> -hsr-recipe <recipes/имя.json> -hsr-out <папка>
//     [-hsr-mode bake|probe] [-hsr-frames 0,10,20]   (только эти кадры — для проверки)
//
// Рецепт (JSON): deps (список бандлов от `hsx deps`), fps, len, space (gamma|linear),
// ldr (8-битный буфер, как у HS), layers[] — префабы: prefab (guid в каталоге HS),
// spell (имя корня спелла, если префаб — обёртка), at (секунда старта), pos/usePos,
// only (оставить одно поддерево), place/usePlace (куда поставить only), scale, clip (имя
// клипа аниматора; пусто — самый длинный), hide[] (пути от корня, не рисовать),
// measure[] (пути: в лог — прямоугольник на экране 960x540);
// textures[] — замены текстур HS своими (name — имя текстуры HS, file — PNG).
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using System.Linq;
using System.Text;
using UnityEditor;
using UnityEngine;
using UnityEngine.Playables;
using UnityEngine.Rendering;

public static class HsRender
{
    [Serializable] public class TexSwap { public string name; public string file; }

    [Serializable]
    public class Layer
    {
        public string prefab;
        public string spell = "";
        public float at;
        public float[] pos = new float[3];
        public bool usePos;
        public string only = "";
        public float[] place = new float[3];
        public bool usePlace;
        public float scale = 1f;
        public string clip = "";
        // клипы аниматора по очереди (состояния FSM): name, at — секунда от начала слоя
        public ClipAt[] clips = new ClipAt[0];
        // секунда (от начала слоя), когда частицы перестают рождаться (ParticleStopAction); < 0 — никогда
        public float stopAt = -1f;
        public string[] hide = new string[0];
        public string[] measure = new string[0];
        // узлы, которые игра кладёт ПОД карту (своя дорожка кадров u###.png)
        public string[] under = new string[0];
        public MatSet[] mats = new MatSet[0];
        // сдвиг узлов в мире (позиция которых не анимирована): node, by [x, y, z]
        public Move[] move = new Move[0];
        // узлы, чья позиция анимирована (полёт жетона HS): держать в локальной точке pos
        // каждый кадр — эффект формируется в точке посадки
        public Pin[] pin = new Pin[0];
        // узлы крупнее в by раз по всем осям от своей опорной точки (лучи Norgannon: край лент
        // уходит за верх экрана); масштаб из анимации тоже умножается каждый кадр
        public Grow[] grow = new Grow[0];
        // узлы, частицы которых не рисовать (всё поддерево; сетки остаются)
        public string[] hidePS = new string[0];
        // частицы под своей дорожкой HS (ControlRandomizedTrack — без кода игры Timeline
        // её не играет): node, start, end — секунды от начала слоя
        public Control[] controls = new Control[0];
        // узлы, которые FSM включает сам (ActivateGameObject): включить с начала слоя
        public string[] show = new string[0];
        // не играть Timeline префаба: всё по FSM — clip/clips и controls
        public bool noTimeline;
        // как в HsBrowser: у узлов с подходящим именем (и их поддерева) не рисовать сетки —
        // частицы, разрезы и шлейфы внутри узла жетона остаются (hide прячет узел целиком)
        public string hideMeshRx = "";
        // силуэты жетона HS, которые hideMeshRx не ловит (частицы «Minion Token» у Renferal, овалы
        // Mesh_Minion_Glow, Mesh_RevealGlow): у узлов, чей путь от корня (как в probe.txt) подходит,
        // выключить только их собственный рендерер — сетку или частицы, дети остаются
        public string hideRx = "";
        // как в HsBrowser: спелл по FSM, у которого все рендереры выключены (их включает код
        // HS), — включить узлы-контейнеры без рендереров и частиц
        public bool wakeContainers;
        // компонент HS RenderToTexture (Lich King: иней на всю доску) — его кода нет: узел rtt
        // (без поддерева rttAlpha) снимается отдельно на чёрном — цвет, rttAlpha — маска
        // (яркость = непрозрачность); иней ложится в дорожку «под картой» под всё остальное
        public string rtt = "";
        public string rttAlpha = "";
        public float rttOpacity = 1f;
        // растянуть узел rtt (доска HS меньше нашей): множитель localScale x, y, z
        public float[] rttScale = new float[0];
        // мягкий край инея у границы сеток HS, пикселей кадра 960x540
        public int rttFeather = 0;
        // огибающая непрозрачности инея (EaseColor $RenderPlaneAlpha в FSM): [от, до] — проявление, [от, до] — угасание, секунды слоя
        public float[] rttFade = new float[0];
        // перекраска в тон карты: у материалов узлов tintNodes (с поддеревом) в цветах
        // tintProps оттенок HSV заменяется на tintHue (0..1), насыщенность и яркость — как в HS
        public float tintHue = -1f;
        // насыщенность (>= 0 — заменить; 0 — серый/чёрный тон) и множитель яркости
        public float tintSat = -1f;
        public float tintVal = 1f;
        public string[] tintNodes = new string[0];
        public string[] tintProps = { "_WhiteColor", "_MidColor", "_LastColor" };
    }

    [Serializable]
    public class Control
    {
        public string node;
        public float start;
        public float end;
        // >= 0: с этой секунды частицы не рождаются, живущие доживают (ParticleStopAction), узел включён до end
        public float stop = -1f;
    }

    [Serializable]
    public class ClipAt
    {
        public string name;
        public float at;
    }

    [Serializable]
    public class Move
    {
        public string node;
        public float[] by = new float[3];
    }

    [Serializable]
    public class Pin
    {
        public string node;
        public float[] pos = new float[3];
    }

    [Serializable]
    public class Grow
    {
        public string node;
        public float by = 1f;
    }

    // правка свойства материала узла: value для float, color (rgba) для цвета
    [Serializable]
    public class MatSet
    {
        public string node;
        public string prop;
        public float value;
        public float[] color = new float[0];
    }

    [Serializable]
    public class Recipe
    {
        public string deps;
        public int fps = 20;
        public float len = 4.6f;
        public string space = "gamma";
        public bool ldr = true;
        // Extra canvas on each side, in 960x540 design pixels. Projection stays unchanged.
        public int padding = 0;
        public Layer[] layers = new Layer[0];
        public TexSwap[] textures = new TexSwap[0];
        // перекраска готового кадра (цвет частиц и текстур, которого не достаёт tintProps):
        // оттенки в полосе hueFrom [от, до] (от > до — через 0) сдвигаются к hueTo, разброс
        // оттенков внутри полосы сохраняется долей hueKeep; насыщенность и яркость — как в HS
        public float[] hueFrom = new float[0];
        public float hueTo = -1f;
        public float hueKeep = 0.25f;
    }

    static void HueMap(Color32[] px, Recipe r)
    {
        if (r.hueTo < 0f || r.hueFrom.Length != 2) return;
        float lo = r.hueFrom[0], hi = r.hueFrom[1];
        float width = hi >= lo ? hi - lo : hi + 1f - lo;
        for (int i = 0; i < px.Length; i++)
        {
            var c = px[i];
            if ((c.r | c.g | c.b) == 0) continue;
            Color.RGBToHSV(c, out var h, out var s, out var v);
            if (s < 0.05f) continue;
            float d = h - lo;
            if (d < 0f) d += 1f;
            if (d > width) continue;
            float nh = r.hueTo + (d - width / 2f) * r.hueKeep;
            nh -= Mathf.Floor(nh);
            Color32 n = Color.HSVToRGB(nh, s, v);
            n.a = c.a;
            px[i] = n;
        }
    }

    // слой в сцене: корень, его директоры, аниматоры с клипами и «свои» частицы
    internal class Live
    {
        public Layer spec;
        public GameObject root;
        public PlayableDirector[] dirs;
        public (GameObject go, AnimationClip clip, float at)[] clips;
        public ParticleSystem[] loose;
        public Renderer[] under = new Renderer[0];
        public (GameObject go, ParticleSystem[] ps, float start, float end, float stop)[] controls = new (GameObject, ParticleSystem[], float, float, float)[0];
        // перекрашенные в тон карты: цвета, которые пишет анимация, перекрашиваются каждый кадр
        public Renderer[] tinted = new Renderer[0];
        // спрятанные (hide): анимация HS может включать их снова (m_IsActive) — прячутся каждый кадр
        public GameObject[] hidden = new GameObject[0];
        // погашенные рендереры (hideMeshRx, hideRx, hidePS): анимация HS включает их снова
        // (m_Enabled — Xavius: свечение формы жетона) — гасятся каждый кадр
        public List<Renderer> off = new List<Renderer>();
        public HashSet<Renderer> offWoke = new HashSet<Renderer>();
        // RenderToTexture: цвет и маска (Layer.rtt)
        public Renderer[] rttRgb = new Renderer[0];
        public Renderer[] rttMask = new Renderer[0];
        // Layer.grow: узел, множитель, масштаб без него и последний выставленный
        public List<(Transform t, float by, Vector3 bas, Vector3 last)> grow = new List<(Transform, float, Vector3, Vector3)>();
    }

    static Color Tint(Color c, Layer l)
    {
        Color.RGBToHSV(c, out _, out var s, out var v);
        var n = Color.HSVToRGB(l.tintHue, l.tintSat >= 0f ? l.tintSat : s, v * l.tintVal, true);
        n.a = c.a;
        return n;
    }

    // камера доски HS (BoardCameras/Main Camera)
    static readonly Vector3 CamPos = new Vector3(-7.795f, 19.598f, -5.965f);
    static readonly Vector3 CamFwd = new Vector3(0f, -0.998f, 0.056f);
    static readonly Vector3 CamUp = new Vector3(0f, 0.056f, 0.998f);
    const float CamFov = 34.87f;
    const int W = 1920, H = 1080;
    // кадр = среднее K x K пикселей рендера: 480x270 (HsFx-82, владелец 2026-10-29) — шейдер HsPlay рисует
    // блоком 2x2 пикселя экрана 960x540, больше деталей на экран не попадает
    const int K = 4;

    internal static readonly List<AssetBundle> Bundles = new List<AssetBundle>();
    static readonly StringBuilder log = new StringBuilder();

    static string Arg(string name, string def = "")
    {
        var a = Environment.GetCommandLineArgs();
        int i = Array.IndexOf(a, "-hsr-" + name);
        return i >= 0 && i + 1 < a.Length ? a[i + 1] : def;
    }

    // окно HsBrowser: без лога в консоль, последнее сообщение — в его строку состояния
    internal static bool Quiet;
    internal static string Last = "";

    static void Log(string s)
    {
        Last = s;
        if (Quiet) return;
        log.AppendLine(s);
        Debug.Log("[hsr] " + s);
    }

    static Vector3 V(float[] a) => new Vector3(a[0], a[1], a[2]);

    public static void Run()
    {
        var outDir = Arg("out");
        Directory.CreateDirectory(outDir);
        try
        {
            var recipePath = Arg("recipe");
            var recipe = JsonUtility.FromJson<Recipe>(File.ReadAllText(recipePath));
            var space = recipe.space == "gamma" ? ColorSpace.Gamma : ColorSpace.Linear;
            if (PlayerSettings.colorSpace != space) PlayerSettings.colorSpace = space;
            Log("color space " + QualitySettings.activeColorSpace);
            EnsureTimeFeature();
            Main(recipe, Path.GetDirectoryName(Path.GetFullPath(recipePath)), outDir);
        }
        catch (Exception e) { Log("ERROR " + e); }
        finally
        {
            File.WriteAllText(Path.Combine(outDir, "hsr_log.txt"), log.ToString());
            foreach (var b in Bundles) b.Unload(true);
            Bundles.Clear();
        }
    }

    // время шейдеров = время кадра (HsTimeFeature) — во всех рендерерах URP проекта
    internal static void EnsureTimeFeature()
    {
        foreach (var guid in AssetDatabase.FindAssets("t:UniversalRendererData"))
        {
            var path = AssetDatabase.GUIDToAssetPath(guid);
            if (!path.StartsWith("Assets/")) continue;
            var data = AssetDatabase.LoadAssetAtPath<UnityEngine.Rendering.Universal.UniversalRendererData>(path);
            if (data == null || data.rendererFeatures.Any(f => f is HsTimeFeature)) continue;
            var feature = ScriptableObject.CreateInstance<HsTimeFeature>();
            feature.name = "HsTime";
            AssetDatabase.AddObjectToAsset(feature, data);
            data.rendererFeatures.Add(feature);
            data.SetDirty();
            EditorUtility.SetDirty(data);
            AssetDatabase.SaveAssets();
            Log("time feature added to " + path);
        }
    }

    static void Main(Recipe recipe, string baseDir, string outDir)
    {
        var win = Arg("win");
        int failed = 0;
        foreach (var line in File.ReadAllLines(Path.Combine(baseDir, recipe.deps)))
        {
            if (!line.StartsWith("bundle ")) continue;
            var b = AssetBundle.LoadFromFile(Path.Combine(win, line.Substring(7).Trim()));
            if (b != null) Bundles.Add(b); else failed++;
        }
        Log($"bundles loaded {Bundles.Count}, failed {failed}");

        var lives = new List<Live>();
        foreach (var spec in recipe.layers)
        {
            var live = Spawn(spec);
            if (live == null) return;
            lives.Add(live);
        }
        SwapTextures(recipe, baseDir, lives);
        var cam = MakeCamera();
        if (Arg("mode", "bake") == "probe")
        {
            foreach (var l in lives) Probe(l, outDir);
            return;
        }
        Bake(recipe, lives, cam, outDir);
    }

    internal static Live Spawn(Layer spec)
    {
        GameObject prefab = null;
        foreach (var b in Bundles)
            if (b.Contains(spec.prefab)) { prefab = b.LoadAsset<GameObject>(spec.prefab); break; }
        if (prefab == null) { Log("prefab not found " + spec.prefab); return null; }
        // обёртка (Super) ссылается на сам спелл — он загружен вместе с ней
        var src = prefab;
        if (spec.spell != "")
        {
            src = Resources.FindObjectsOfTypeAll<GameObject>()
                .FirstOrDefault(g => g.name == spec.spell && g.transform.parent == null && !g.scene.IsValid());
            if (src == null) { Log("spell not found " + spec.spell); return null; }
        }
        var go = UnityEngine.Object.Instantiate(src);
        go.name = src.name;
        if (spec.usePos) go.transform.position = V(spec.pos);
        Log($"layer {go.name} at {spec.at}");

        foreach (var p in spec.show)
        {
            var t = go.transform.Find(p);
            if (t != null) t.gameObject.SetActive(true); else Log("show: not found " + p);
        }
        var hidden = new List<GameObject>();
        foreach (var p in spec.hide)
        {
            var t = go.transform.Find(p);
            if (t == null) { Log("hide: not found " + p); continue; }
            t.gameObject.SetActive(false);
            hidden.Add(t.gameObject);
        }
        Transform focus = go.transform;
        if (spec.only != "")
        {
            focus = go.transform.Find(spec.only);
            if (focus == null) { Log("only: not found " + spec.only); return null; }
            // всё, что не на пути к focus и не под ним, выключается
            for (var t = focus; t != go.transform; t = t.parent)
                foreach (Transform sib in t.parent)
                    if (sib != t) sib.gameObject.SetActive(false);
            if (spec.usePlace) focus.position = V(spec.place);
            focus.localScale *= spec.scale;
        }

        foreach (var mv in spec.move)
        {
            var t = go.transform.Find(mv.node);
            if (t != null) t.position += V(mv.by); else Log("move: not found " + mv.node);
        }
        foreach (var ms in spec.mats)
        {
            var t = go.transform.Find(ms.node);
            var r = t ? t.GetComponent<Renderer>() : null;
            if (r == null) { Log("mats: not found " + ms.node); continue; }
            var m = r.material;  // свой экземпляр, общий материал бандла не трогаем
            if (ms.color.Length == 4) m.SetColor(ms.prop, new Color(ms.color[0], ms.color[1], ms.color[2], ms.color[3]));
            else m.SetFloat(ms.prop, ms.value);
        }
        var tinted = new List<Renderer>();
        if (spec.tintHue >= 0f)
            foreach (var p in spec.tintNodes)
            {
                var t = go.transform.Find(p);
                if (t == null) { Log("tint: not found " + p); continue; }
                foreach (var r in t.GetComponentsInChildren<Renderer>(true))
                {
                    tinted.Add(r);
                    var m = r.material;  // свой экземпляр
                    foreach (var prop in spec.tintProps)
                    {
                        if (!m.HasProperty(prop)) continue;
                        var c = m.GetColor(prop);
                        m.SetColor(prop, Tint(c, spec));
                        Log($"tint {r.name} {prop}: {c} -> {m.GetColor(prop)}");
                    }
                }
            }
        var live = new Live { spec = spec, root = go, tinted = tinted.ToArray(), hidden = hidden.ToArray() };
        foreach (var g in spec.grow)
        {
            var t = go.transform.Find(g.node);
            if (t == null) { Log("grow: not found " + g.node); continue; }
            live.grow.Add((t, g.by, t.localScale, new Vector3(float.NaN, 0f, 0f)));
        }
        live.under = spec.under.Select(p => go.transform.Find(p)).Where(t => t != null)
            .SelectMany(t => t.GetComponentsInChildren<Renderer>(true)).ToArray();
        live.dirs = spec.noTimeline ? new PlayableDirector[0] : focus.GetComponentsInChildren<PlayableDirector>(true);
        foreach (var d in live.dirs)
        {
            d.timeUpdateMode = DirectorUpdateMode.Manual;
            d.playOnAwake = false;
            d.RebuildGraph();
        }
        var clips = new List<(GameObject, AnimationClip, float)>();
        foreach (var an in focus.GetComponentsInChildren<Animator>(true))
        {
            var cs = an.runtimeAnimatorController ? an.runtimeAnimatorController.animationClips : new AnimationClip[0];
            Log($"animator {an.name}: " + string.Join(", ", cs.Select(c => $"{c.name} {c.length:0.###}s")));
            // аниматор без своих клипов — цель дорожки Animation Timeline: остаётся включённым
            an.enabled = cs.Length == 0 && live.dirs.Length > 0;
            // clip "timeline": все аниматоры ведёт Timeline (Lady Prestor: контроллеры взяты
            // от других карт, их клипы — чужие)
            if (spec.clip == "timeline")
            {
                an.enabled = live.dirs.Length > 0;
                continue;
            }
            if (spec.clips.Length > 0)
            {
                // состояния аниматора по сценарию (FSM): клип с секунды at от начала слоя
                foreach (var ca in spec.clips)
                {
                    var c = cs.FirstOrDefault(x => x.name == ca.name);
                    if (c != null) clips.Add((an.gameObject, c, ca.at)); else Log("clip not found " + ca.name);
                }
                continue;
            }
            var clip = spec.clip != "" ? cs.FirstOrDefault(c => c.name == spec.clip) : cs.OrderByDescending(c => c.length).FirstOrDefault();
            if (clip != null) clips.Add((an.gameObject, clip, 0f));
        }
        // старая анимация Unity (компонент Animation, клип legacy; Whitemane: FSM
        // AnimationPlaythroughAction) — клип по умолчанию (или clip рецепта) с начала слоя
        foreach (var la in focus.GetComponentsInChildren<Animation>(true))
        {
            la.playAutomatically = false;
            la.Stop();
            la.enabled = false;
            var named = spec.clip != "" ? la[spec.clip] : null;
            var lc = named != null ? named.clip : la.clip;
            if (lc == null)
                foreach (AnimationState st in la) { lc = st.clip; break; }
            Log($"legacy animation {la.name}: {(lc != null ? $"{lc.name} {lc.length:0.###}s" : "-")}");
            if (lc != null) clips.Add((la.gameObject, lc, 0f));
        }
        live.clips = clips.ToArray();
        // частицы, которыми не управляет Timeline, проигрываются с начала слоя; зерно
        // случайности постоянное, иначе каждый кадр — другой набор частиц
        live.loose = focus.GetComponentsInChildren<ParticleSystem>(true)
            .Where(p => p.GetComponentInParent<PlayableDirector>(true) == null).ToArray();
        uint seed = 1;
        foreach (var p in focus.GetComponentsInChildren<ParticleSystem>(true))
        {
            p.Stop(false, ParticleSystemStopBehavior.StopEmittingAndClear);
            p.useAutoRandomSeed = false;
            p.randomSeed = 7919u * seed++;
        }
        foreach (var p in spec.hidePS)
        {
            var t = go.transform.Find(p);
            if (t == null) { Log("hidePS: not found " + p); continue; }
            foreach (var r in t.GetComponentsInChildren<ParticleSystemRenderer>(true)) { r.enabled = false; live.off.Add(r); }
        }
        var ctl = new List<(GameObject, ParticleSystem[], float, float, float)>();
        foreach (var c in spec.controls)
        {
            var t = go.transform.Find(c.node);
            if (t == null) { Log("controls: not found " + c.node); continue; }
            ctl.Add((t.gameObject, t.GetComponentsInChildren<ParticleSystem>(true), c.start, c.end, c.stop));
        }
        live.controls = ctl.ToArray();
        // частицы своих дорожек идут только по ним
        var owned = new HashSet<ParticleSystem>(ctl.SelectMany(c => c.Item2));
        live.loose = live.loose.Where(p => !owned.Contains(p)).ToArray();
        var nodes = go.GetComponentsInChildren<Transform>(true);
        if (spec.wakeContainers && !nodes.Any(tr => tr.gameObject.activeInHierarchy && tr.GetComponent<Renderer>() != null))
            foreach (var tr in nodes)
                if (!tr.gameObject.activeSelf && !hidden.Contains(tr.gameObject) && tr.GetComponent<Renderer>() == null && tr.GetComponent<ParticleSystem>() == null)
                    tr.gameObject.SetActive(true);
        if (spec.hideMeshRx != "")
        {
            var rx = new System.Text.RegularExpressions.Regex(spec.hideMeshRx);
            foreach (var tr in nodes.Where(tr => rx.IsMatch(tr.name)))
                foreach (var r in tr.GetComponentsInChildren<Renderer>(true))
                    if (r is MeshRenderer || r is SkinnedMeshRenderer)
                    {
                        r.enabled = false;
                        // трещины земли (Minion_CrackedEarth) анимация включает — так было в HsBrowser, остаются
                        if (!r.name.Contains("CrackedEarth")) live.off.Add(r);
                    }
        }
        if (spec.hideRx != "")
        {
            var rx = new System.Text.RegularExpressions.Regex(spec.hideRx);
            foreach (var tr in nodes)
            {
                var path = AnimationUtility.CalculateTransformPath(tr, go.transform);
                if (rx.IsMatch(path) && tr.TryGetComponent<Renderer>(out var r)) { r.enabled = false; live.off.Add(r); Log("hideRx: " + path); }
            }
        }
        if (spec.rtt != "")
        {
            var rr = go.transform.Find(spec.rtt);
            var ra = spec.rttAlpha != "" ? go.transform.Find(spec.rttAlpha) : null;
            if (rr == null || spec.rttAlpha != "" && ra == null) Log("rtt: not found " + spec.rtt + " / " + spec.rttAlpha);
            else
            {
                live.rttMask = ra ? ra.GetComponentsInChildren<Renderer>(true).Where(r => r.enabled).ToArray() : new Renderer[0];
                var mask = new HashSet<Renderer>(live.rttMask);
                // сетки цвета в префабе выключены (их рисует код HS) — берутся все
                live.rttRgb = rr.GetComponentsInChildren<Renderer>(true).Where(r => !mask.Contains(r)).ToArray();
                Log($"rtt {spec.rtt}: rgb {live.rttRgb.Length}, mask {live.rttMask.Length}");
                if (spec.rttScale.Length == 3) rr.localScale = Vector3.Scale(rr.localScale, V(spec.rttScale));
            }
        }
        return live;
    }

    static void SwapTextures(Recipe recipe, string baseDir, List<Live> lives)
    {
        if (recipe.textures.Length == 0) return;
        var mine = new Dictionary<string, Texture2D>();
        foreach (var s in recipe.textures)
        {
            var tex = new Texture2D(2, 2, TextureFormat.RGBA32, true, false);
            tex.LoadImage(File.ReadAllBytes(Path.Combine(baseDir, s.file)));
            tex.filterMode = FilterMode.Trilinear;
            tex.wrapMode = TextureWrapMode.Clamp;
            tex.Apply(true);
            tex.name = s.name + "_own";
            mine[s.name] = tex;
        }
        int swapped = 0;
        foreach (var l in lives)
            foreach (var r in l.root.GetComponentsInChildren<Renderer>(true))
                foreach (var m in r.sharedMaterials)
                {
                    if (m == null) continue;
                    foreach (var prop in m.GetTexturePropertyNames())
                    {
                        var t = m.GetTexture(prop);
                        if (t != null && mine.TryGetValue(t.name, out var own))
                        {
                            own.wrapMode = t.wrapMode;
                            m.SetTexture(prop, own);
                            swapped++;
                        }
                    }
                }
        Log($"textures swapped {swapped}");
    }

    internal static Camera MakeCamera()
    {
        var cam = new GameObject("HsCam").AddComponent<Camera>();
        cam.transform.position = CamPos;
        cam.transform.rotation = Quaternion.LookRotation(CamFwd, CamUp);
        cam.fieldOfView = CamFov;
        cam.nearClipPlane = 0.3f;
        cam.farClipPlane = 500f;
        cam.clearFlags = CameraClearFlags.SolidColor;
        cam.aspect = (float)W / H;
        return cam;
    }

    static MaterialPropertyBlock Mpb;

    internal static void Pose(List<Live> lives, double t)
    {
        Mpb ??= new MaterialPropertyBlock();
        foreach (var l in lives)
        {
            double tau = t - l.spec.at;
            bool on = tau >= 0;
            if (l.root.activeSelf != on) l.root.SetActive(on);
            if (!on) continue;
            foreach (var d in l.dirs) { d.time = tau; d.Evaluate(); }
            // у каждого аниматора — последний начавшийся клип
            foreach (var g in l.clips.GroupBy(c => c.go))
            {
                var cur = g.Where(c => c.at <= tau).OrderBy(c => c.at).LastOrDefault();
                if (cur.clip != null) cur.clip.SampleAnimation(g.Key, (float)Math.Min(tau - cur.at, cur.clip.length));
            }
            foreach (var h in l.hidden)
                if (h.activeSelf) h.SetActive(false);
            foreach (var r in l.off)
                if (r.enabled)
                {
                    r.enabled = false;
                    if (l.offWoke.Add(r)) Log($"off: анимация включила {AnimationUtility.CalculateTransformPath(r.transform, l.root.transform)} ({tau:0.00} с)");
                }
            // узел держится в точке посадки (без полёта из-за края экрана HS)
            foreach (var p in l.spec.pin)
            {
                var t0 = l.root.transform.Find(p.node);
                if (t0 != null) t0.localPosition = new Vector3(p.pos[0], p.pos[1], p.pos[2]);
            }
            // масштаб не тронут анимацией — остаётся наш, от прежней основы; записан — новая основа
            for (int gi = 0; gi < l.grow.Count; gi++)
            {
                var (gt, by, bas, last) = l.grow[gi];
                var b = gt.localScale == last ? bas : gt.localScale;
                gt.localScale = b * by;
                l.grow[gi] = (gt, by, b, gt.localScale);
            }
            // анимация пишет цвета материала в блок свойств рендерера — перекрасить и их
            foreach (var r in l.tinted)
            {
                r.GetPropertyBlock(Mpb);
                bool any = false;
                foreach (var prop in l.spec.tintProps)
                    if (Mpb.HasVector(prop) || Mpb.HasColor(prop))
                    {
                        Mpb.SetColor(prop, Tint(Mpb.GetColor(prop), l.spec));
                        any = true;
                    }
                if (any) r.SetPropertyBlock(Mpb);
            }
            // свои дорожки HS: объект включён только на своём отрезке, частицы — с его начала
            foreach (var (cgo, cps, s0, s1, sst) in l.controls)
            {
                bool act = tau >= s0 && tau < s1;
                if (cgo.activeSelf != act) cgo.SetActive(act);
                if (!act) continue;
                foreach (var p in cps)
                {
                    if (sst < 0f || tau <= sst) { p.Simulate((float)(tau - s0), false, true, true); continue; }
                    p.Simulate(sst - s0, false, true, true);
                    p.Stop(false, ParticleSystemStopBehavior.StopEmitting);
                    p.Simulate((float)tau - sst, false, false, true);
                }
            }
            foreach (var p in l.loose)
            {
                float stop = l.spec.stopAt;
                if (stop < 0f || tau <= stop) { p.Simulate((float)tau, false, true, true); continue; }
                // частицы родились до stopAt, дальше только живут (ParticleStopAction)
                p.Simulate(stop, false, true, true);
                p.Stop(false, ParticleSystemStopBehavior.StopEmitting);
                p.Simulate((float)tau - stop, false, false, true);
            }
        }
    }

    static void Measure(List<Live> lives, Camera cam, int frame)
    {
        // Keep diagnostics in the original design coordinates with overscan.
        float height = cam.targetTexture != null ? cam.targetTexture.height : H;
        float padding = (height - H) / 4f;
        foreach (var l in lives)
            foreach (var path in l.spec.measure)
            {
                var t = l.root.transform.Find(path);
                var r = t ? t.GetComponent<Renderer>() : null;
                if (t != null && r == null)
                {
                    // узел без сетки — точка его позиции на экране 960x540
                    var p = cam.WorldToScreenPoint(t.position);
                    Log($"measure f{frame} {path}: point {p.x / 2 - padding:0.#}, {(height - p.y) / 2 - padding:0.#}");
                    continue;
                }
                if (r == null) continue;
                var b = r.bounds;
                float x0 = 1e9f, y0 = 1e9f, x1 = -1e9f, y1 = -1e9f;
                for (int k = 0; k < 8; k++)
                {
                    var c = b.center + Vector3.Scale(b.extents, new Vector3((k & 1) * 2 - 1, (k >> 1 & 1) * 2 - 1, (k >> 2) * 2 - 1));
                    var s = cam.WorldToScreenPoint(c);
                    // экран 960x540, y вниз
                    x0 = Mathf.Min(x0, s.x / 2 - padding); x1 = Mathf.Max(x1, s.x / 2 - padding);
                    y0 = Mathf.Min(y0, (height - s.y) / 2 - padding); y1 = Mathf.Max(y1, (height - s.y) / 2 - padding);
                }
                Log($"measure f{frame} {path}: x {x0:0.#}..{x1:0.#}  y {y0:0.#}..{y1:0.#}  ({x1 - x0:0.#} x {y1 - y0:0.#})");
            }
    }

    static void Bake(Recipe recipe, List<Live> lives, Camera cam, string outDir)
    {
        int padding = Mathf.Max(0, recipe.padding);
        int width = W + padding * 4, height = H + padding * 4;
        // W/H have two render pixels per design pixel. Widen the frustum rather
        // than scaling the effect: the old 960x540 region retains its projection.
        cam.aspect = (float)width / height;
        cam.fieldOfView = padding == 0 ? CamFov :
            2f * Mathf.Atan(Mathf.Tan(CamFov * Mathf.Deg2Rad * 0.5f) * height / H) * Mathf.Rad2Deg;
        cam.allowHDR = !recipe.ldr;
        var rt = new RenderTexture(width, height, 24, recipe.ldr ? RenderTextureFormat.ARGB32 : RenderTextureFormat.ARGBHalf);
        cam.targetTexture = rt;
        var fmt = recipe.ldr ? TextureFormat.RGBA32 : TextureFormat.RGBAFloat;
        var black = new Texture2D(width, height, fmt, false, true);
        var white = new Texture2D(width, height, fmt, false, true);
        var png = new Texture2D(width / K, height / K, TextureFormat.RGBA32, false, true);
        int n = Mathf.CeilToInt(recipe.len * recipe.fps);
        var only = Arg("frames", "");
        var pick = only == "" ? null : new HashSet<int>(only.Split(',').Select(int.Parse));
        // -hsr-from N: дозапечь с кадра N (после сбоя)
        int from = int.Parse(Arg("from", "0"));
        // RenderToTexture (Layer.rtt): его рендереры рисуются только своими проходами
        var rttRgb = lives.SelectMany(l => l.rttRgb).ToArray();
        var rttMask = lives.SelectMany(l => l.rttMask).ToArray();
        var rttSet = new HashSet<Renderer>(rttRgb.Concat(rttMask));
        float rttOp = lives.Where(l => l.spec.rtt != "").Select(l => l.spec.rttOpacity).DefaultIfEmpty(1f).First();
        int rttFeather = lives.Where(l => l.spec.rtt != "").Select(l => l.spec.rttFeather).DefaultIfEmpty(0).First();
        var rttFade = lives.Where(l => l.spec.rtt != "").Select(l => l.spec.rttFade).DefaultIfEmpty(new float[0]).First();
        foreach (var r in rttSet) r.enabled = false;
        var all = lives.SelectMany(l => l.root.GetComponentsInChildren<Renderer>(true)).Where(r => !rttSet.Contains(r)).ToArray();
        var underAll = new HashSet<Renderer>(lives.SelectMany(l => l.under));
        var underFrames = new List<int>();
        Color[] Grab(Renderer[] set, Color bg)
        {
            foreach (var r in set) r.enabled = true;
            cam.backgroundColor = bg;
            cam.Render();
            RenderTexture.active = rt;
            black.ReadPixels(new Rect(0, 0, width, height), 0, 0);
            RenderTexture.active = null;
            foreach (var r in set) r.enabled = false;
            return black.GetPixels();
        }
        // иней: premultiplied-цвет сеток (на чёрном и белом фоне), умноженный на маску, K x K -> 1 пиксель
        Color32[] Frost(float tsec)
        {
            var shown = all.Where(r => r.enabled).ToArray();
            foreach (var r in shown) r.enabled = false;
            var pc = Grab(rttRgb, Color.black);
            var pw = Grab(rttRgb, Color.white);
            var pm = Grab(rttMask, Color.black);
            float op = rttOp;
            if (rttFade.Length == 4)
                op *= Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(rttFade[0], rttFade[1], tsec)) * (1f - Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(rttFade[2], rttFade[3], tsec)));
            foreach (var r in shown) r.enabled = true;
            int w2 = width / K, h2 = height / K;
            var po = new Color[w2 * h2];
            var inside = new float[w2 * h2];
            for (int y = 0; y < h2; y++)
                for (int x = 0; x < w2; x++)
                {
                    float r = 0, g = 0, b = 0, a = 0, c = 0;
                    for (int dy = 0; dy < K; dy++)
                        for (int dx = 0; dx < K; dx++)
                        {
                            int k = (y * K + dy) * width + x * K + dx;
                            float m = Mathf.Clamp01((pm[k].r + pm[k].g + pm[k].b) / 3f) * op;
                            float cov = Mathf.Clamp01(1f - ((pw[k].r - pc[k].r) + (pw[k].g - pc[k].g) + (pw[k].b - pc[k].b)) / 3f);
                            r += pc[k].r * m; g += pc[k].g * m; b += pc[k].b * m; a += cov * m;
                            c = Mathf.Max(c, cov > 0.02f ? 1f : 0f);
                        }
                    po[y * w2 + x] = new Color(r / (K * K), g / (K * K), b / (K * K), a / (K * K));
                    inside[y * w2 + x] = c;
                }
            // мягкий край сеток (rttFeather, пикселей экрана 960x540): гаснет к границе сетки, у края экрана — нет
            if (rttFeather > 0)
            {
                var soft = inside;
                for (int pass = 0; pass < 2; pass++)
                {
                    soft = BoxBlur(soft, w2, h2, rttFeather / K, true);
                    soft = BoxBlur(soft, w2, h2, rttFeather / K, false);
                }
                for (int k = 0; k < po.Length; k++) po[k] *= Mathf.Clamp01((soft[k] - 0.5f) * 2f) * inside[k];
            }
            return po.Select(c => (Color32)new Color(Mathf.Clamp01(c.r), Mathf.Clamp01(c.g), Mathf.Clamp01(c.b), Mathf.Clamp01(c.a))).ToArray();
        }
        void Save(string file, Color32[] below = null)
        {
            var px = Shot(cam, rt, black, white, file);
            // слой ниже (иней доски): остальное поверх него, premultiplied
            if (below != null)
                for (int k = 0; k < px.Length; k++)
                {
                    float t = 1f - px[k].a / 255f;
                    px[k] = new Color32((byte)Mathf.Min(255, px[k].r + below[k].r * t), (byte)Mathf.Min(255, px[k].g + below[k].g * t),
                        (byte)Mathf.Min(255, px[k].b + below[k].b * t), (byte)Mathf.Min(255, px[k].a + below[k].a * t));
                }
            HueMap(px, recipe);
            png.SetPixels32(px);
            // без Apply: EncodeToPNG читает пиксели из памяти, выгрузка в видеопамять не нужна
            File.WriteAllBytes(Path.Combine(outDir, file), png.EncodeToPNG());
        }
        for (int i = 0; i <= n; i++)
        {
            if (pick != null && !pick.Contains(i) || i < from) continue;
            Pose(lives, (double)i / recipe.fps);
            HsTimeFeature.time = (float)i / recipe.fps;
            HsTimeFeature.delta = 1f / recipe.fps;
            if (i % 10 == 0) Measure(lives, cam, i);
            // дорожка «над картой»: всё, кроме узлов under
            var shown = all.Where(r => r.enabled && r.gameObject.activeInHierarchy).ToArray();
            var under = shown.Where(underAll.Contains).ToArray();
            foreach (var r in under) r.enabled = false;
            Save($"f{i:000}.png");
            foreach (var r in under) r.enabled = true;
            // дорожка «под картой»: только узлы under (и иней RenderToTexture под ними)
            var frost = rttRgb.Length > 0 ? Frost((float)i / recipe.fps) : null;
            if (under.Length > 0 || frost != null)
            {
                var rest = shown.Where(r => !underAll.Contains(r)).ToArray();
                foreach (var r in rest) r.enabled = false;
                Save($"u{i:000}.png", frost);
                foreach (var r in rest) r.enabled = true;
                underFrames.Add(i);
            }
        }
        // дорожка «под картой» — по файлам в папке: запекание можно доделывать по частям
        var unders = Directory.GetFiles(outDir, "u*.png").Select(p => Path.GetFileNameWithoutExtension(p).Substring(1))
            .Select(int.Parse).OrderBy(x => x);
        File.WriteAllText(Path.Combine(outDir, "meta.json"),
            "{\"fps\": " + recipe.fps + ", \"frames\": " + (n + 1) + ", \"premultiplied\": true, \"under\": [" +
            string.Join(", ", unders) + "]" + (padding > 0 ? $", \"canvas\": [{-padding}, {-padding}, {960 + padding * 2}, {540 + padding * 2}]" : "") + "}\n");
        HsTimeFeature.time = -1f;
        Log($"frames {n + 1}");
    }


    // скользящее среднее по строкам (horiz) или столбцам; за краем кадра — значение края
    static float[] BoxBlur(float[] src, int w, int h, int rad, bool horiz)
    {
        var dst = new float[src.Length];
        int len = horiz ? w : h, lines = horiz ? h : w;
        for (int l = 0; l < lines; l++)
        {
            int Idx(int i) { i = Mathf.Clamp(i, 0, len - 1); return horiz ? l * w + i : i * w + l; }
            float sum = 0;
            for (int i = -rad; i <= rad; i++) sum += src[Idx(i)];
            for (int i = 0; i < len; i++)
            {
                dst[Idx(i)] = sum / (2 * rad + 1);
                sum += src[Idx(i + rad + 1)] - src[Idx(i - rad)];
            }
        }
        return dst;
    }

    // кадр на чёрном и белом фоне -> premultiplied-цвет и непрозрачность, K x K -> 1 пиксель (кадр 480x270)
    static Color32[] Shot(Camera cam, RenderTexture rt, Texture2D black, Texture2D white, string name)
    {
        int width = rt.width, height = rt.height;
        foreach (var (bg, tx) in new[] { (Color.black, black), (Color.white, white) })
        {
            cam.backgroundColor = bg;
            cam.Render();
            RenderTexture.active = rt;
            tx.ReadPixels(new Rect(0, 0, width, height), 0, 0);
            RenderTexture.active = null;
        }
        var pb = black.GetPixels();
        var pw = white.GetPixels();
        var po = new Color32[width / K * (height / K)];
        int nans = 0;
        for (int y = 0; y < height / K; y++)
            for (int x = 0; x < width / K; x++)
            {
                float r = 0, g = 0, bl = 0, a = 0;
                for (int dy = 0; dy < K; dy++)
                    for (int dx = 0; dx < K; dx++)
                    {
                        int k = (y * K + dy) * width + x * K + dx;
                        var cb = pb[k];
                        var cw = pw[k];
                        if (float.IsNaN(cb.r + cb.g + cb.b + cw.r + cw.g + cw.b)) { nans++; continue; }
                        r += cb.r; g += cb.g; bl += cb.b;
                        a += 1f - ((cw.r - cb.r) + (cw.g - cb.g) + (cw.b - cb.b)) / 3f;
                    }
                Color32 c32 = new Color(Mathf.Clamp01(r / (K * K)), Mathf.Clamp01(g / (K * K)), Mathf.Clamp01(bl / (K * K)), Mathf.Clamp01(a / (K * K)));
                // чисто аддитивный пиксель — альфа 1/255: игра сжимает кадры WebP с потерями
                // (альфа без потерь) и не рисует пиксели с нулевой альфой — там только шум
                if (c32.a == 0 && (c32.r | c32.g | c32.b) != 0) c32.a = 1;
                po[y * (width / K) + x] = c32;
            }
        if (nans > 0) Log($"{name}: NaN samples {nans}");
        return po;
    }

    static void Probe(Live l, string outDir)
    {
        var sb = new StringBuilder();
        foreach (var t in l.root.GetComponentsInChildren<Transform>(true))
        {
            var names = t.GetComponents<Component>().Select(c => c == null ? "<missing>" : c.GetType().Name);
            // путь от корня — его же берут hide/controls; ren=False — рендерер погашен рецептом
            var path = t == l.root.transform ? t.name : AnimationUtility.CalculateTransformPath(t, l.root.transform);
            var r = t.GetComponent<Renderer>();
            var extra = r == null ? "" : $"  ren={r.enabled}";
            if (r is ParticleSystemRenderer pr)
                extra += $"  mode={pr.renderMode}" + (pr.renderMode == ParticleSystemRenderMode.Mesh && pr.mesh != null ? $" mesh={pr.mesh.name}" : "");
            sb.AppendLine($"{path}  active={t.gameObject.activeInHierarchy}{extra}  [{string.Join(", ", names)}]");
            if (r != null)
                foreach (var m in r.sharedMaterials.Where(m => m != null))
                    sb.AppendLine($"    mat {m.name} shader={m.shader.name} supported={m.shader.isSupported} tex=[" +
                        string.Join(" ", m.GetTexturePropertyNames().Select(p => m.GetTexture(p)).Where(x => x != null).Select(x => x.name)) + "]");
        }
        File.AppendAllText(Path.Combine(outDir, "probe.txt"), $"=== {l.root.name}\n" + sb);
        Log("probe " + l.root.name);
    }
}
