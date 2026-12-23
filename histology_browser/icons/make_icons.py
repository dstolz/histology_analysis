"""Write the histology browser's button and toolbar icons as SVG files.

    python histology_browser/icons/make_icons.py

writes every icon into the folder this script is in, where
HistologyImageBrowser.iconPath finds them. The SVG files are committed, so the
app never needs Python; edit an icon here and run the script again, rather
than editing its SVG by hand.

Each icon is drawn on a 24-unit grid with 2-unit round strokes and shown at
16 px, so every icon has the same weight. INK draws the object; one accent
colour says what kind of act it is: blue moves or shows, green adds or keeps,
red takes away, amber is the line ROI (the colour it is drawn in on the tiles),
teal is the brain surface. The one exception is white, for an icon on the
filled blue of the Load button.
"""
import os, sys

INK = "#455463"
BLUE = "#1b6ec2"
GREEN = "#1f8a4c"
RED = "#c8372d"
AMBER = "#d99100"
TEAL = "#0f8b8d"
FOLDER_FILL = "#f7d77c"
FOLDER_EDGE = "#a87a14"
TINT = "#cfe1f5"


def s(d, colour=INK, width=2, extra="", cap="round"):
    return (f'<path d="{d}" fill="none" stroke="{colour}" stroke-width="{width}" '
            f'stroke-linecap="{cap}" stroke-linejoin="round"{extra}/>')


def f(d, colour):
    return f'<path d="{d}" fill="{colour}" stroke="none"/>'


def dot(cx, cy, r, colour=INK):
    return f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{colour}"/>'


def ring(cx, cy, r, colour=INK, fill="none", width=2):
    return (f'<circle cx="{cx}" cy="{cy}" r="{r}" fill="{fill}" stroke="{colour}" '
            f'stroke-width="{width}"/>')


FOLDER = "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"


def folder(*inside):
    return [f'<path d="{FOLDER}" fill="{FOLDER_FILL}" stroke="{FOLDER_EDGE}" '
            f'stroke-width="1.6" stroke-linejoin="round"/>', *inside]


# A line ROI on the diagonal, ends marked the way the editor marks them.
def roi_line(x1, y1, x2, y2, colour=AMBER, ends=True):
    parts = [s(f"M{x1} {y1}L{x2} {y2}", colour, 2.6)]
    if ends:
        parts += [ring(x1, y1, 1.9, INK, "#ffffff", 1.4), ring(x2, y2, 1.9, INK, "#ffffff", 1.4)]
    return parts


BAND = "M8.8 20.8L20.8 8.8L15.2 3.2L3.2 15.2z"

ICONS = {
    # -- moving through the sections -------------------------------------
    "arrow-up": [s("M12 19V5", BLUE), s("M5 12l7-7 7 7", BLUE)],
    "arrow-down": [s("M12 5v14", BLUE), s("M19 12l-7 7-7-7", BLUE)],
    "arrow-left": [s("M19 12H5", BLUE), s("M12 19l-7-7 7-7", BLUE)],
    "arrow-right": [s("M5 12h14", BLUE), s("M12 5l7 7-7 7", BLUE)],
    "to-top": [s("M5 4h14"), s("M12 20V9", BLUE), s("M7 13l5-5 5 5", BLUE)],
    "to-bottom": [s("M5 20h14"), s("M12 4v11", BLUE), s("M7 11l5 5 5-5", BLUE)],
    "select-all": [s("M3 7l2 2 4-4", BLUE), s("M3 13l2 2 4-4", BLUE), s("M3 19l2 2 4-4", BLUE),
                   s("M12 7h9"), s("M12 13h9"), s("M12 19h9")],
    "measured": [ring(12, 12, 9, GREEN), s("M8 12.5l3 3 5-6", GREEN)],
    "filter-reset": [s("M2 4h14l-5.5 7v6.5L7.5 19v-8z"), s("M16 14l5 5M21 14l-5 5", RED)],

    # -- the dataset -----------------------------------------------------
    "reload": [s("M20 12a8 8 0 1 1-2.34-5.66", BLUE), s("M20 4v4h-4", BLUE)],
    # reload again in white, for the filled Load button.
    "reload-light": [s("M20 12a8 8 0 1 1-2.34-5.66", "#ffffff", 2.6),
                     s("M20 4v4h-4", "#ffffff", 2.6)],
    "folder-choose": folder(dot(8, 13, 1.3), dot(12, 13, 1.3), dot(16, 13, 1.3)),
    "folder-open": folder(s("M9.5 16l5-5", BLUE), s("M10.5 11h4v4", BLUE)),
    "folder-root": folder(s("M8.5 13.2L12 10.2l3.5 3", BLUE), s("M9.8 12.4V16.5h4.4v-4.1", BLUE)),
    "columns": [f("M3 6a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v3H3z", TINT),
                s("M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"),
                s("M3 9h18"), s("M9 4v16"), s("M15 4v16")],

    # -- the view and getting it out --------------------------------------
    "figure": [s("M4 4h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"),
               s("M2 8.5h20"), dot(5, 6.3, 0.9), dot(7.8, 6.3, 0.9),
               s("M5.5 17l3.5-4 3 2.5 5.5-5.5", BLUE)],
    "export-image": [s("M3.5 3h11A1.5 1.5 0 0 1 16 4.5v9a1.5 1.5 0 0 1-1.5 1.5h-11A1.5 1.5 0 0 1 2 13.5v-9A1.5 1.5 0 0 1 3.5 3z"),
                     ring(6.2, 7, 1.4, INK, "none", 1.6),
                     s("M2.5 13.5l4-4 3 3 2.5-2.5 3.5 3.5", INK, 1.6),
                     s("M19.5 11v10", BLUE), s("M16 17.5l3.5 3.5 3.5-3.5", BLUE)],
    "export-data": [s("M3.5 3h10A1.5 1.5 0 0 1 15 4.5v11a1.5 1.5 0 0 1-1.5 1.5h-10A1.5 1.5 0 0 1 2 15.5v-11A1.5 1.5 0 0 1 3.5 3z"),
                    s("M2 8h13", INK, 1.6), s("M2 12.5h13", INK, 1.6), s("M8.5 3v14", INK, 1.6),
                    s("M12 20.5h10", BLUE), s("M19 17.5l3 3-3 3", BLUE)],
    "microscope": [f("M8 3h5v8H8z", TINT), s("M8 3h5v8H8z"), s("M10.5 11v3"),
                   s("M6 15h9"), s("M13 6.5c4.2 0 6.5 3 6.5 7.2V21"), s("M4 21h17"),
                   s("M7 2h7", BLUE, 2.4)],
    "side-by-side": [f("M4 5h6v14H4z", TINT), f("M14 5h6v14h-6z", TINT),
                     s("M4 5h6v14H4z"), s("M14 5h6v14h-6z")],
    "panel-left": [f("M5 4h4v16H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z", TINT),
                   s("M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"),
                   s("M9 4v16")],
    "panel-top": [f("M5 4h14a2 2 0 0 1 2 2v3H3V6a2 2 0 0 1 2-2z", TINT),
                  s("M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z"),
                  s("M3 9h18")],

    # -- line ROIs ---------------------------------------------------------
    "roi-line": roi_line(5, 19, 19, 5),
    "roi-add": [*roi_line(4, 20, 13, 11), s("M18 3v8M14 7h8", GREEN)],
    "roi-draw": [s("M3.5 20.5L11 13", AMBER, 2.6), ring(3.5, 20.5, 1.9, INK, "#ffffff", 1.4),
                 s("M11.5 12.5l1-4L18.8 2.2a1.5 1.5 0 0 1 2.1 0l.9.9a1.5 1.5 0 0 1 0 2.1L15.5 11.5z")],
    "pencil": [s("M15.5 4.5l4 4L8.5 19.5 3 21l1.5-5.5z", BLUE), s("M13 7l4 4", BLUE)],
    "tag": [s("M3 4.5A1.5 1.5 0 0 1 4.5 3H11l10 10-8 8L3 11z"), dot(7.5, 7.5, 1.6, AMBER)],
    "save": [s("M5 3h11l5 5v11a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z", BLUE),
             s("M7 3v5h8V3", BLUE), s("M7 21v-7h10v7", BLUE)],
    "revert": [s("M9 14L4 9l5-5", RED), s("M4 9h10.5a5.5 5.5 0 0 1 0 11H11", RED)],

    # -- the brain surface on a line ----------------------------------------
    "wand": [s("M3 21L14 10", INK, 2.4), s("M14 10l2-2", TEAL, 2.4),
             s("M18 2.5v5M15.5 5h5", TEAL, 1.8), s("M21 11v3M19.5 12.5h3", TEAL, 1.6),
             s("M11 2.5v3M9.5 4h3", TEAL, 1.6)],
    "crosshair": [ring(12, 12, 7, TEAL), s("M12 1.5v5M12 17.5v5M1.5 12h5M17.5 12h5", TEAL),
                  dot(12, 12, 1.6, TEAL)],
    "eraser": [f("M3.7 14.6L9 9.3l6.3 6.3L10 21H8z", "#f4b6b1"),
               s("M8 21l-4.3-4.3a1.5 1.5 0 0 1 0-2.1L14.6 3.7a1.5 1.5 0 0 1 2.1 0l4.6 4.6a1.5 1.5 0 0 1 0 2.1L11 21z", RED),
               s("M9 9.3l6.3 6.3", RED), s("M11 21h10")],

    # -- overlay switches ----------------------------------------------------
    "ov-band": [f(BAND, "#fbe7b3"), s(BAND, AMBER, 1.6, ' stroke-dasharray="2.4 2"'),
                s("M6 18L18 6", AMBER, 2.4)],
    "ov-shade": [s("M3.5 20.5L7.75 16.25", "#3b0f70", 3.6, cap="butt"),
                 s("M7.75 16.25L12 12", "#8c2981", 3.6, cap="butt"),
                 s("M12 12L16.25 7.75", "#de4968", 3.6, cap="butt"),
                 s("M16.25 7.75L20.5 3.5", "#fe9f6d", 3.6, cap="butt")],
    "ov-surface": [*roi_line(4, 20, 20, 4, ends=False), s("M5 11l8 8", TEAL, 2.8)],
    "ov-grid": [s(BAND, AMBER, 1.6), s("M6 18L18 6", AMBER, 2.2),
                s("M7.2 11.2l5.6 5.6M11.2 7.2l5.6 5.6", INK, 1.3),
                s("M5.2 13.2L13.2 5.2M10.8 18.8L18.8 10.8", INK, 1.1, ' stroke-dasharray="1.5 1.5"')],

    "ov-scale": [s("M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z"),
                 s("M10 16.5h7", BLUE, 3, cap="butt")],

    "contrast": [f("M12 3a9 9 0 0 1 0 18z", INK), ring(12, 12, 9)],

    # -- dialogs -------------------------------------------------------------
    "eye": [s("M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z"), ring(12, 12, 3, BLUE)],
    "eye-off": [s("M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7-10-7-10-7z"), ring(12, 12, 3, INK),
                s("M3 3l18 18", RED)],
    "check": [s("M4 12.5l5 5L20 6.5", GREEN, 2.4)],
    "cancel": [s("M6 6l12 12M18 6L6 18", RED, 2.2)],
    "restore": [s("M4 12a8 8 0 1 0 2.34-5.66"), s("M4 4v4h4"), dot(12, 12, 1.6, BLUE)],
    "plug": [s("M9 2v5M15 2v5"), s("M6 7h12v4a6 6 0 0 1-12 0z", GREEN), s("M12 17v5")],
    "external-link": [s("M19 14v5a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2h5"),
                      s("M14 3h7v7", BLUE), s("M10 14L21 3", BLUE)],
    "keyboard": [s("M4 6h16a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z"),
                 s("M6 10h.01M10 10h.01M14 10h.01M18 10h.01", INK, 2.2),
                 s("M7 14h10", BLUE)],
}


def write(folder_path):
    os.makedirs(folder_path, exist_ok=True)
    for name, parts in ICONS.items():
        body = "\n  ".join(parts)
        text = ('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" '
                f'viewBox="0 0 24 24">\n  {body}\n</svg>\n')
        with open(os.path.join(folder_path, name + ".svg"), "w", newline="\n") as fh:
            fh.write(text)
    print(len(ICONS), "icons written to", folder_path)


if __name__ == "__main__":
    write(sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__)))
