"""يحمّل خامات ونماذج واقعية مجانية (CC0) من Poly Haven أثناء البناء على GitHub.
لا يفشل البناء أبداً: إن تعذّر التحميل تستخدم اللعبة الخامات المولّدة برمجياً."""
import json, os, sys, urllib.request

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

# شخصيات بشرية واقعية (أفاتارات مبنية من صور حقيقية). تُحمَّل أثناء البناء ولا تُرفع إلى المستودع.
# الترخيص: للاستخدام غير التجاري (CC BY-NC / شروط Ready Player Me / Avaturn / AvatarSDK).
TH = "https://raw.githubusercontent.com/met4citizen/TalkingHead/1563de184c19b310de4b636664d5835e2c74dbba/avatars/"
TJ = "https://raw.githubusercontent.com/mrdoob/three.js/0e5031993fafa522200cfee7dc6a177009c96198/examples/models/gltf/"
CHARACTERS = {
    0: TH + "avatarsdk.glb",       # عمر
    1: TH + "avaturn.glb",         # ليلى
    2: TJ + "readyplayer.me.glb",  # يوسف
    3: TH + "brunette.glb",        # مريم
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


def fetch_characters():
    ok = {}
    for idx, url in CHARACTERS.items():
        path = f"assets/characters/{idx}.glb"
        for attempt in range(3):
            try:
                download(url, path)
                with open(path, "rb") as f:
                    head = f.read(4)
                if head != b"glTF" or os.path.getsize(path) < 100_000:
                    raise ValueError("not a valid glb")
                ok[idx] = os.path.getsize(path)
                break
            except Exception as e:
                print("character", idx, "attempt", attempt + 1, "failed:", e)
                if os.path.exists(path):
                    os.remove(path)
    print("Characters:", json.dumps(ok))


if __name__ == "__main__":
    main()
