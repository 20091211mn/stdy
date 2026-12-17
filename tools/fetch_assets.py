"""يحمّل خامات ونماذج واقعية مجانية (CC0) من Poly Haven أثناء البناء على GitHub.
لا يفشل البناء أبداً: إن تعذّر التحميل تستخدم اللعبة الخامات المولّدة برمجياً."""
import io, json, os, struct, sys, urllib.request, wave

API = "https://api.polyhaven.com"
OUT = "assets/ph"
UA = {"User-Agent": "shared-mind-build/1.0"}

# الخانة -> (كلمات مفضلة في الاسم بالترتيب، تصنيف)
TEXTURES = {
    "floor": (["concrete_floor_worn", "concrete_floor", "floor_tiles", "concrete"], "floor"),
    "wall": (["painted_plaster", "plastered_wall", "plaster", "beige_wall", "wall"], "wall"),
    "wall_low": (["painted_concrete", "concrete_wall", "concrete"], "concrete"),
    "ceiling": (["ceiling", "plaster", "concrete"], "concrete"),
    "concrete": (["concrete_wall", "brushed_concrete", "concrete"], "concrete"),
    "wood": (["wood_table", "dark_wood", "wood"], "wood"),
    "metal": (["metal_plate", "rusty_metal", "metal"], "metal"),
    "metal_green": (["green_metal", "painted_metal", "metal"], "metal"),
}
MODELS = {
    # الغرفة 1: المختبر
    "desk": ["office_desk", "desk", "table"],
    "chair": ["schoolchair_01", "wooden_chair"],
    "plant": ["potted_plant", "plant"],
    "box": ["cardboard_box", "box"],
    "shelf": ["shelf_01", "wooden_bookshelf", "shelf"],
    "trash": ["metal_trash_can"],
    "micro": ["industrial_microscope"],
    "extinguisher": ["korean_fire_extinguisher_01"],
    "cart": ["industrial_storage_cart"],
    "notepads": ["office_notepads"],
    "lamp": ["desk_lamp", "lamp"],
    "bunsen": ["bunsen_burner"],
    "multimeter": ["retro_multimeter"],
    "stationery": ["stationery_supplies"],
    # صندوق كهرباء قديم إضافي (زخرفي فقط، بجانب لوحة الفيوز التفاعلية) — واقعي من Poly Haven
    "fusebox_old": ["power_box_01", "utility_box_01", "utility_box_02"],
    # الغرفة 2: المكتبة
    "armchair": ["armchair_01", "modern_arm_chair_01"],
    "bust": ["marble_bust_01"],
    "trunk": ["treasure_chest"],
    "teaset": ["tea_set_01"],
    "magnifier": ["magnifying_glass_01"],
    "encyclopedia": ["book_encyclopedia_set_01", "decorative_book_set_01"],
    # oillamp: مُزال مؤقتاً — ملف vintage_oil_lamp.gltf من Poly Haven يُسقط Godot 4.7.2
    # بانهيار (segfault) أثناء load() في كل مرة (مُتكرر، ليس عطلاً عابراً بالشبكة)؛
    # البديل: لا يُعرض مجسّم للمصباح الزيتي إطلاقاً (مجرد غياب عنصر صغير، لا كسر للمشهد).
}

# مؤثرات صوتية حقيقية (مسجّلة، CC0) من حزمة Kenney "Interface Sounds" (ترخيص CC0 مؤكَّد)،
# معاد توزيعها بصيغة wav جاهزة داخل مستودع Calinou (مُساهم أساسي في محرّك Godot) على GitHub.
# كل ملف يُحوَّل تلقائياً إلى أحادي القناة 16-bit (المطلوب في app.gd) بلا أي مكتبة خارجية.
SFX_BASE = ("https://raw.githubusercontent.com/Calinou/kenney-interface-sounds/"
            "4596a49eaf5a533948d49a47467f606bcdea70ff/addons/kenney_interface_sounds/")
SFX = {
    "ui_click": "click_001.wav",
    "ui_tick": "tick_001.wav",
    "bong": "bong_001.wav",
    "switch_on": "switch_001.wav",
    "switch_off": "switch_003.wav",
    "metal_click": "click_004.wav",
    "latch": "close_002.wav",
    "spark": "glitch_002.wav",
    "powerup": "maximize_003.wav",
    "paper_b": "scratch_002.wav",
    "cloth": "scroll_002.wav",
    # الأسماء الباقية في app.gd (step_a/b/c, creak_door, creak_1/2/3, thud_a/b, clang_a/b/c,
    # iron, paper_a, hum, amb) لم يُعثر لها على مصدر CC0 موثوق هذه الدفعة — تبقى اللعبة
    # تستخدم توليدها الإجرائي البديل تلقائياً (نفس آلية Build.model() الآمنة دائماً).
}

# لوحة شخصية حقيقية فوق المدفأة: "Malle Babbe" لفرانس هالس (١٦٣٣-١٦٣٥، معرض برلين) —
# ملك عام تماماً (الفنان توفي ١٦٦٦)، نصفية قريبة الإطار من نسبة لوحتنا، وجو مناسب تماماً
# (ابتسامة غريبة وبومة على الكتف). عبر إعادة توجيه Special:FilePath القياسية في Wikimedia.
PORTRAIT_URL = "https://commons.wikimedia.org/wiki/Special:FilePath/Frans_Hals_021.jpg?width=1024"

# شخصيات بشرية واقعية (أفاتارات مبنية من صور حقيقية). تُحمَّل أثناء البناء ولا تُرفع إلى المستودع.
# الترخيص: للاستخدام غير التجاري (CC BY-NC / شروط Ready Player Me / Avaturn / AvatarSDK) إلا ما ذُكر خلاف ذلك (CC0).
# كل خانة قائمة بدائل مرتّبة: يُجرَّب الأول، فإن فشل التحميل/التحقق يُجرَّب التالي، وهكذا حتى البديل الأخير المضمون.
TH = "https://raw.githubusercontent.com/met4citizen/TalkingHead/1563de184c19b310de4b636664d5835e2c74dbba/avatars/"
TJ = "https://raw.githubusercontent.com/mrdoob/three.js/0e5031993fafa522200cfee7dc6a177009c96198/examples/models/gltf/"
RPM = "https://models.readyplayer.me/"
CHARACTERS = {
    0: [TH + "avatarsdk.glb"],       # عمر — بلا تغيير
    # ليلى: جُرِّب mpfb.glb (رخصة CC0) لكنه تبيّن أنه شخصية افتراضية عامة من MakeHuman
    # بقميص شعار البرنامج نفسه وملامح غير مميزة — نتيجة أسوأ بصرياً لا أفضل، فأُلغي
    1: [TH + "avaturn.glb"],        # بلا تغيير (لم يُعثر على بديل واقعي آمن أفضل فعلياً)
    2: [
        "https://readyplayerme.github.io/visage/male.glb",  # يوسف — نموذج ذكر رسمي من Ready Player Me
        RPM + "65fa409029044c117cbd3e3c.glb",                # احتياطي: معرّف RPM مؤكَّد التوافق مع Godot
        RPM + "66039f031791600d6e5147b0.glb",                # احتياطي ثانٍ
        TJ + "readyplayer.me.glb",                           # احتياطي أخير: النموذج الحالي
    ],
    3: [TH + "brunette.glb"],       # مريم — بلا تغيير (لم يُعثر على بديل واقعي آمن ومؤكَّد مختلف)
}


def get_json(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=40) as r:
        return json.load(r)


def download(url, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=120) as r:
        data = r.read()
    with open(path, "wb") as f:
        f.write(data)


def pick(assets, prefs, used):
    keys = sorted(assets.keys())
    for p in prefs:
        for k in keys:
            if p in k.lower() and k not in used and "rocking" not in k.lower():
                return k
    return None


def find_map(files, names):
    for key, val in files.items():
        if key.lower() in names and isinstance(val, dict):
            res = val.get("1k") or val.get("2k")
            if res and "jpg" in res:
                return res["jpg"]["url"]
    return None


def main():
    report = {}
    try:
        tex = get_json(API + "/assets?t=textures")
    except Exception as e:
        print("Poly Haven unreachable:", e)
        return
    used = set()
    for slot, (prefs, _cat) in TEXTURES.items():
        try:
            key = pick(tex, prefs, used)
            if not key:
                continue
            used.add(key)
            files = get_json(f"{API}/files/{key}")
            maps = {
                "diff": find_map(files, {"diffuse", "diff", "albedo"}),
                "nor": find_map(files, {"nor_gl"}),
                "rough": find_map(files, {"rough", "roughness"}),
            }
            if not maps["diff"]:
                continue
            for m, url in maps.items():
                if url:
                    download(url, f"{OUT}/tex/{slot}_{m}.jpg")
            report[slot] = key
        except Exception as e:
            print("texture", slot, "failed:", e)
    try:
        models = get_json(API + "/assets?t=models")
    except Exception as e:
        models = {}
        print("models list failed:", e)
    print("ALL MODELS:", " ".join(sorted(models.keys())))
    print("ALL TEXTURES:", " ".join(sorted(tex.keys())))
    used = set()
    for slot, prefs in MODELS.items():
        try:
            key = pick(models, prefs, used)
            if not key:
                continue
            used.add(key)
            files = get_json(f"{API}/files/{key}")
            g = files["gltf"]["1k"]["gltf"]
            base = f"{OUT}/models/{slot}"
            download(g["url"], f"{base}/{slot}.gltf")
            # الملفات المرافقة بنفس المسارات النسبية التي يشير إليها ملف gltf
            for rel, info in g.get("include", {}).items():
                download(info["url"], f"{base}/{rel}")
            # إعادة تسمية ملف gltf لا تغيّر المسارات الداخلية؛ نتأكد من بقاء الأصلي أيضاً
            report["model_" + slot] = key
        except Exception as e:
            print("model", slot, "failed:", e)
    print("Poly Haven assets:", json.dumps(report, indent=1))
    fetch_characters()
    fetch_portrait()
    fetch_sfx()


def _wav_to_mono16(data: bytes) -> bytes:
    """يحوّل بايتات wav إلى أحادي القناة 16-bit بلا أي مكتبة خارجية (بلا audioop)."""
    src = wave.open(io.BytesIO(data), "rb")
    nch = src.getnchannels()
    sw = src.getsampwidth()
    rate = src.getframerate()
    n = src.getnframes()
    frames = src.readframes(n)
    src.close()
    if sw != 2:
        raise ValueError("sample width غير مدعوم: %d" % sw)
    if nch == 1:
        mono_frames = frames
    else:
        vals = struct.unpack("<%dh" % (n * nch), frames)
        out = []
        for i in range(n):
            s = sum(vals[i * nch:(i + 1) * nch]) // nch
            out.append(max(-32768, min(32767, s)))
        mono_frames = struct.pack("<%dh" % n, *out)
    buf = io.BytesIO()
    dst = wave.open(buf, "wb")
    dst.setnchannels(1)
    dst.setsampwidth(2)
    dst.setframerate(rate)
    dst.writeframes(mono_frames)
    dst.close()
    return buf.getvalue()


def fetch_sfx():
    ok = []
    for name, fname in SFX.items():
        try:
            url = SFX_BASE + fname
            with urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=40) as r:
                raw = r.read()
            mono = _wav_to_mono16(raw)
            path = "assets/sfx/%s.wav" % name
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "wb") as f:
                f.write(mono)
            ok.append(name)
        except Exception as e:
            print("sfx", name, "failed:", e)
    print("SFX fetched:", json.dumps(ok))


def fetch_portrait():
    path = "assets/ph/portrait/portrait.jpg"
    try:
        download(PORTRAIT_URL, path)
        size = os.path.getsize(path)
        if size < 15_000:
            raise ValueError("ملف صغير جداً، على الأرجح ليس صورة حقيقية")
        print("Portrait fetched:", size, "bytes")
    except Exception as e:
        print("portrait fetch failed:", e)
        if os.path.exists(path):
            os.remove(path)


def fetch_characters():
    ok = {}
    for idx, urls in CHARACTERS.items():
        path = f"assets/characters/{idx}.glb"
        candidates = urls if isinstance(urls, list) else [urls]
        done = False
        for url in candidates:
            for attempt in range(2):
                try:
                    download(url, path)
                    with open(path, "rb") as f:
                        head = f.read(4)
                    if head != b"glTF" or os.path.getsize(path) < 100_000:
                        raise ValueError("not a valid glb")
                    ok[idx] = {"bytes": os.path.getsize(path), "src": url}
                    done = True
                    break
                except Exception as e:
                    print("character", idx, "url", url, "attempt", attempt + 1, "failed:", e)
                    if os.path.exists(path):
                        os.remove(path)
            if done:
                break
        if not done:
            print("character", idx, "ALL candidates failed — سيُستخدم الجسد الإجرائي البديل")
    print("Characters:", json.dumps(ok, indent=1))


if __name__ == "__main__":
    main()
