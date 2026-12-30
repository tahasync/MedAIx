"""Generate Android RemoteViews layouts and theme resources for MedAIx widgets."""

from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
RES = ROOT / "app/android/app/src/main/res"
ANDROID = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", ANDROID)


def write(path, text):
    target = RES / path
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(text + "\n", encoding="utf-8")


def shape(color, radius, stroke=None):
    border = f'<stroke android:width="1dp" android:color="{stroke}"/>' if stroke else ""
    return (f'<shape xmlns:android="{ANDROID}" android:shape="rectangle">'
            f'<solid android:color="{color}"/><corners android:radius="{radius}dp"/>'
            f'{border}</shape>')


def vector(name, paths, width=24, height=24):
    body = "".join(f'<path android:fillColor="{color}" android:pathData="{data}"/>'
                   for color, data in paths)
    write(f"drawable/{name}.xml",
          f'<vector xmlns:android="{ANDROID}" android:width="{width}dp" '
          f'android:height="{height}dp" android:viewportWidth="{500 if name == "ic_medaix_widget_mark" else 24}" '
          f'android:viewportHeight="{480 if name == "ic_medaix_widget_mark" else 24}">{body}</vector>')


brand = ET.parse(ROOT / "brand/medaix-symbol.svg").getroot()
paths = [p.attrib["d"] for p in brand if p.tag.endswith("path")]
vector("ic_medaix_widget_mark", list(zip(["@color/medaix_widget_text", "@color/medaix_lavender"], paths)), 18, 18)
icons = {
    "water": "M12,2 C10,6 5,11 5,15 A7,7 0,0 0 19,15 C19,11 14,6 12,2 Z",
    "walk": "M13,5 A2,2 0,1 0 13,1 A2,2 0,0 0 13,5 M10,7 L7,12 L4,14 L5,16 L9,14 L11,11 L13,15 L10,22 L12,23 L16,16 L14,11 L17,13 L21,13 L21,11 L18,11 L14,7 Z",
    "sync": "M12,4 A8,8 0,0 1 20,10 L22,10 L19,14 L16,10 L18,10 A6,6 0,0 0 8,7 L7,5 A8,8 0,0 1 12,4 M12,20 A8,8 0,0 1 4,14 L2,14 L5,10 L8,14 L6,14 A6,6 0,0 0 16,17 L17,19 A8,8 0,0 1 12,20",
    "sleep": "M20,15 A9,9 0,1 1 9,3 A7,7 0,0 0 20,15 Z",
    "steps": "M7,2 C3,3 2,8 3,12 L8,13 C11,8 12,3 7,2 M3,15 L8,16 L8,20 L3,19 Z M17,5 C13,6 12,11 13,15 L18,16 C21,11 22,6 17,5 M13,18 L18,19 L18,23 L13,22 Z",
    "movement": "M2,12 L7,12 L10,5 L14,19 L17,11 L22,11 L22,13 L18,13 L14,23 L10,9 L8,14 L2,14 Z",
}
for name, data in icons.items():
    vector(f"ic_widget_{name}", [("@color/medaix_widget_text", data)], 16, 16)
    if name in ("water", "sync"):
        vector(f"ic_widget_{name}_primary", [("@color/medaix_widget_primary_text", data)], 16, 16)

for name, color, radius, stroke in [
    ("widget_card_background", "surface", 24, "@color/medaix_widget_border"),
    ("widget_action_secondary_shape", "action", 14, None),
    ("widget_action_primary_shape", "primary", 14, None),
    ("widget_score", "primary", 16, None),
    *[(f"widget_stat_{name}", f"stat_{name}", 14, None) for name in ("water", "steps", "sleep", "movement")],
]:
    write(f"drawable/{name}.xml", shape(f"@color/medaix_widget_{color}", radius, stroke))
for name in ("primary", "secondary"):
    write(f"drawable/widget_action_{name}.xml",
          f'<ripple xmlns:android="{ANDROID}" android:color="@color/medaix_widget_ripple">'
          f'<item android:drawable="@drawable/widget_action_{name}_shape"/></ripple>')
write("drawable/widget_progress.xml", f'''<layer-list xmlns:android="{ANDROID}">
    <item android:id="@android:id/background" android:drawable="@drawable/widget_track"/>
    <item android:id="@android:id/progress"><clip android:drawable="@drawable/widget_fill"/></item>
</layer-list>''')
write("drawable/widget_track.xml", shape("@color/medaix_widget_track", 8))
write("drawable/widget_fill.xml", shape("@color/medaix_widget_primary", 8))

ns = lambda key: f"{{{ANDROID}}}{key}"


def node(tag, **attrs):
    return ET.Element(tag, {ns(key): str(value) for key, value in attrs.items()})


# Android attribute names use camelCase.
def layout(width="match_parent", height="wrap_content", **attrs):
    return node("LinearLayout", layout_width=width, layout_height=height, **attrs)


def view(tag, width, height, **attrs):
    attrs.update(layout_width=width, layout_height=height)
    return node(tag, **attrs)


def label(text, size, color="text", **attrs):
    return view("TextView", "wrap_content", "wrap_content", text=text,
                textSize=f"{size}sp", textColor=f"@color/medaix_widget_{color}", **attrs)


def icon(name):
    return view("ImageView", "18dp", "18dp", src=f"@drawable/{name}", importantForAccessibility="no")


def save_layout(name, root):
    # Replace Python-friendly attribute spelling with Android's XML names.
    for item in root.iter():
        for key in list(item.attrib):
            if "_" in key:
                item.attrib[key.replace("layout_width", "layout_width").replace("layout_height", "layout_height")] = item.attrib.pop(key)
    ET.indent(root, space="    ")
    write(f"layout/{name}.xml", ET.tostring(root, encoding="unicode").replace("layout_width", "layout_width"))


# Build XML with native attribute names, keeping resource IDs used by the providers.
def root(id):
    return view("LinearLayout", "match_parent", "match_parent", id=f"@+id/{id}",
                orientation="vertical", padding="10dp", background="@drawable/widget_card_background")


def button(id, text, image, primary=False, weight=False):
    item = view("LinearLayout", "0dp" if weight else "54dp", "48dp",
                id=f"@+id/{id}", orientation="vertical", gravity="center",
                paddingHorizontal="4dp", paddingVertical="6dp", minHeight="46dp",
                background="@drawable/widget_action_" + ("primary" if primary else "secondary"))
    item.append(view("ImageView", "16dp", "16dp", scaleType="fitCenter",
                     importantForAccessibility="no",
                     src=f"@drawable/ic_widget_{image}" + ("_primary" if primary else "")))
    item.append(view("TextView", "wrap_content", "wrap_content", text=text,
                     textSize="10sp", textStyle="bold", maxLines="1",
                     includeFontPadding="false", gravity="center", layout_marginTop="3dp",
                     textColor="@color/medaix_widget_" + ("primary_text" if primary else "text")))
    if weight:
        item.set(ns("layout_weight"), "1")
    return item


def gap(width):
    return view("TextView", f"{width}dp", "1dp", importantForAccessibility="no")


def header(title, score_id, title_id=None, source_id=None):
    row = layout(orientation="horizontal", gravity="center_vertical")
    row.append(icon("ic_medaix_widget_mark"))
    row.append(gap(5))
    title_view = label(title, 13, textStyle="bold")
    if title_id:
        title_view.set(ns("id"), f"@+id/{title_id}")
    if source_id:
        row.append(title_view)
        row.append(gap(6))
        row.append(view("TextView", "wrap_content", "wrap_content", id=f"@+id/{source_id}",
                         text="Phone", textSize="10sp", textColor="@color/medaix_widget_muted",
                         maxLines="1", maxWidth="90dp", ellipsize="end",
                         paddingHorizontal="6dp", paddingVertical="2dp",
                         background="@drawable/widget_action_secondary_shape"))
        spacer = layout("0dp", "1dp")
        spacer.set(ns("layout_weight"), "1")
        row.append(spacer)
    else:
        title_view.set(ns("layout_weight"), "1")
        title_view.set(ns("layout_width"), "0dp")
        row.append(title_view)
    row.append(view("TextView", "wrap_content", "wrap_content", id=f"@+id/{score_id}",
                    text="0%", textSize="11sp", textStyle="bold", gravity="center",
                    paddingHorizontal="8dp", paddingVertical="3dp",
                    textColor="@color/medaix_widget_primary_text", background="@drawable/widget_score"))
    return row


def progress(id):
    bar = view("ProgressBar", "match_parent", "8dp", id=f"@+id/{id}",
               max="100", progress="0", progressDrawable="@drawable/widget_progress")
    bar.set("style", "?android:attr/progressBarStyleHorizontal")
    return bar


water = root("hydration_widget_root")
water.set(ns("padding"), "12dp")
water.set(ns("orientation"), "horizontal")
water.set(ns("gravity"), "center_vertical")
stats = layout("0dp", "wrap_content", orientation="vertical")
stats.set(ns("layout_weight"), "1")
stats.append(header("MedAIx · Water", "hydration_widget_score", "hydration_widget_title"))
stats.append(label("0 / 0 ml", 13, id="@+id/hydration_widget_total", textStyle="bold", layout_marginTop="4dp"))
water_progress = progress("hydration_widget_progress")
water_progress.set(ns("layout_marginTop"), "6dp")
stats.append(water_progress)
water.append(stats)
water.append(gap(6))
water.append(button("hydration_widget_add_250", "+250", "water"))
water.append(gap(6))
water.append(button("hydration_widget_add_500", "+500", "water", True))
save_layout("widget_medaix_hydration", water)

hub = root("wellness_hub_widget_root")
hub.set(ns("padding"), "8dp")
hub.append(header("MedAIx Wellness", "wellness_hub_score", "wellness_hub_title", "wellness_hub_source"))
hub_progress = progress("wellness_hub_progress")
hub_progress.set(ns("layout_marginTop"), "6dp")
hub_progress.set(ns("layout_marginBottom"), "6dp")
hub.append(hub_progress)
for pair in (("water", "steps"), ("sleep", "movement")):
    row = layout("match_parent", "0dp", orientation="horizontal")
    row.set(ns("layout_weight"), "1")
    row.set(ns("paddingTop"), "6dp")
    for index, name in enumerate(pair):
        if index:
            row.append(gap(6))
        card = layout("0dp", "match_parent", orientation="horizontal", gravity="center_vertical",
                      paddingHorizontal="10dp", paddingVertical="6dp",
                      background=f"@drawable/widget_stat_{name}")
        card.set(ns("layout_weight"), "1")
        card.append(icon(f"ic_widget_{name}"))
        card.append(gap(8))
        copy = layout("0dp", "wrap_content", orientation="vertical")
        copy.set(ns("layout_weight"), "1")
        copy.append(label(name.upper(), 9, color="muted", textStyle="bold"))
        copy.append(label("0", 14, id=f"@+id/wellness_hub_{name}", textStyle="bold",
                          maxLines="1", ellipsize="end"))
        card.append(copy)
        row.append(card)
    hub.append(row)
actions = layout("match_parent", "wrap_content", orientation="horizontal", paddingTop="6dp")
for index, (id, text, image, primary) in enumerate((
    ("add_250", "+250 ml", "water", False), ("add_500", "+500 ml", "water", True),
    ("walk", "+10m Walk", "walk", False), ("sync", "Sync", "sync", True))):
    if index:
        actions.append(gap(6))
    actions.append(button(f"wellness_hub_{id}", text, image, primary, True))
hub.append(actions)
save_layout("widget_medaix_wellness_hub", hub)
