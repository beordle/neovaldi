"""Reads the templates that symbols of an app are drawn in: an SVG with a drawing for some of nine weights and three scales, each on a baseline of its own.

What comes out is in points of the size that a template is set in, 100 to an em, from the left margin and the baseline on.
"""
import math
import re
import xml.etree.ElementTree as ElementTree

# As the weights of a font are apart.
WEIGHTS = {"Ultralight": -0.8, "Thin": -0.6, "Light": -0.4, "Regular": 0, "Medium": 0.23, "Semibold": 0.3, "Bold": 0.4, "Heavy": 0.56, "Black": 0.62}
SCALES = {"S": 0.8, "M": 1, "L": 1.28}
LEVELS = {"primary": 0, "secondary": 1, "tertiary": 2, "quaternary": 3}
NUMBER = r"[+-]?(?:[0-9]+\.?[0-9]*|\.[0-9]+)(?:[eE][+-]?[0-9]+)?"
SIZES = {"M": 2, "L": 2, "H": 1, "V": 1, "C": 6, "S": 4, "Q": 4, "T": 2, "A": 7, "Z": 0}


def multiplied(a, b):
    return (a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1], a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
            a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5])


def matrix(text):
    made = (1, 0, 0, 1, 0, 0)
    for kind, inside in re.findall(r"([a-zA-Z]+)\s*\(([^)]*)\)", text or ""):
        n = [float(number) for number in re.findall(NUMBER, inside)]
        if kind == "matrix":
            step = tuple(n)
        elif kind == "translate":
            step = (1, 0, 0, 1, n[0], n[1] if len(n) > 1 else 0)
        elif kind == "scale":
            step = (n[0], 0, 0, n[1] if len(n) > 1 else n[0], 0, 0)
        elif kind == "rotate":
            turn, (x, y) = math.radians(n[0]), n[1:3] or (0, 0)
            step = multiplied(multiplied((1, 0, 0, 1, x, y), (math.cos(turn), math.sin(turn), -math.sin(turn), math.cos(turn), 0, 0)), (1, 0, 0, 1, -x, -y))
        else:
            raise ValueError(f"the transform {kind} is not known")
        if len(step) != 6:
            raise ValueError("a transform cannot be read")
        made = multiplied(made, step)
    return made


def arc(start, rx, ry, turn, is_large, is_swept, end):
    """The curves of a part of an ellipse, as SVG's notes on implementation have it."""
    rx, ry = abs(rx), abs(ry)
    if start == end:
        return []
    if not rx or not ry:
        return [("L", [end])]
    turn = math.radians(turn)
    cos, sin = math.cos(turn), math.sin(turn)
    dx, dy = (start[0] - end[0]) / 2, (start[1] - end[1]) / 2
    x, y = cos * dx + sin * dy, -sin * dx + cos * dy
    grown = math.sqrt(max((x / rx) ** 2 + (y / ry) ** 2, 1))
    rx, ry = rx * grown, ry * grown
    rest = (rx * ry) ** 2 - (rx * y) ** 2 - (ry * x) ** 2
    share = math.sqrt(max(rest, 0) / ((rx * y) ** 2 + (ry * x) ** 2)) * (-1 if is_large == is_swept else 1)
    cx, cy = share * rx * y / ry, -share * ry * x / rx
    first = math.atan2((y - cy) / ry, (x - cx) / rx)
    along = math.atan2((-y - cy) / ry, (-x - cx) / rx) - first
    if is_swept and along < 0:
        along += 2 * math.pi
    elif not is_swept and along > 0:
        along -= 2 * math.pi
    middle = cos * cx - sin * cy + (start[0] + end[0]) / 2, sin * cx + cos * cy + (start[1] + end[1]) / 2
    count = max(1, math.ceil(abs(along) / (math.pi / 2) - 1e-9))
    step = along / count
    handle = 4 / 3 * math.tan(step / 4)

    def on_ellipse(a, b):
        return middle[0] + cos * rx * a - sin * ry * b, middle[1] + sin * rx * a + cos * ry * b

    curves = []
    for index in range(count):
        a, b = first + index * step, first + (index + 1) * step
        curves.append(("C", [on_ellipse(math.cos(a) - handle * math.sin(a), math.sin(a) + handle * math.cos(a)),
                             on_ellipse(math.cos(b) + handle * math.sin(b), math.sin(b) - handle * math.cos(b)),
                             end if index == count - 1 else on_ellipse(math.cos(b), math.sin(b))]))
    return curves


def outline(text):
    """A path as moves, lines, curves and ends, with every point where it is."""
    made, at, begin, last = [], (0, 0), (0, 0), None
    place = 0

    def number(is_flag=False):
        nonlocal place
        match = re.compile(r"[\s,]*(" + ("[01]" if is_flag else NUMBER) + ")").match(text, place)
        if not match:
            raise ValueError("a path cannot be read")
        place = match.end()
        return float(match.group(1))

    while match := re.compile(r"[\s,]*([A-Za-z])").match(text, place):
        command, place = match.group(1), match.end()
        kind, is_relative = command.upper(), command.islower()
        if kind not in SIZES:
            raise ValueError("a path cannot be read")
        while True:
            n = [number(kind == "A" and index in (3, 4)) for index in range(SIZES[kind])]
            x, y = at if is_relative else (0, 0)
            if kind == "Z":
                made.append(("Z", []))
                at, last = begin, None
                break
            if kind == "H":
                points = [(n[0] + x, at[1])]
            elif kind == "V":
                points = [(at[0], n[0] + y)]
            elif kind == "A":
                points = [(n[5] + x, n[6] + y)]
            else:
                points = [(n[index] + x, n[index + 1] + y) for index in range(0, len(n), 2)]
            # The handle that a smooth curve does not say is that of the one before, on the other side.
            mirrored = (2 * at[0] - last[1][0], 2 * at[1] - last[1][1]) if last and last[0] == {"S": "C", "T": "Q"}.get(kind) else at
            if kind == "S":
                kind_drawn, points = "C", [mirrored] + points
            elif kind == "T":
                kind_drawn, points = "Q", [mirrored] + points
            else:
                kind_drawn = {"H": "L", "V": "L"}.get(kind, kind)
            made += arc(at, *n[:3], n[3] == 1, n[4] == 1, points[0]) if kind == "A" else [(kind_drawn, points)]
            last = (kind_drawn, points[-2]) if kind_drawn in "CQ" else None
            at = points[-1]
            if kind == "M":
                begin, kind = at, "L"
            if not re.compile(r"[\s,]*[-+.0-9]").match(text, place):
                break
    return made


def bounds(paths):
    """The room that is drawn on, which handles may lie outside of."""
    points, at, begin = [], (0, 0), (0, 0)
    for path in paths:
        for kind, given in path:
            if kind == "Z":
                at = begin
                continue
            if kind == "M":
                begin = given[-1]
            else:
                corners, degree = [at] + given, len(given)
                for index in range(0, 25 if degree > 1 else 2):
                    t = index / 24 if degree > 1 else index
                    points.append(tuple(sum(math.comb(degree, k) * (1 - t) ** (degree - k) * t ** k * corner[axis] for k, corner in enumerate(corners)) for axis in (0, 1)))
            at = given[-1]
    if not points:
        return None
    return min(p[0] for p in points), min(p[1] for p in points), max(p[0] for p in points), max(p[1] for p in points)


def between(a, b, share):
    """What lies between two drawings of the same parts, or None if they are not."""
    if [[kind for kind, _ in path["path"]] for path in a] != [[kind for kind, _ in path["path"]] for path in b]:
        return None
    return [{**one, "path": [(kind, [tuple(p + (q - p) * share for p, q in zip(point, end)) for point, end in zip(points, ends)])
                             for (kind, points), (_, ends) in zip(one["path"], other["path"])]} for one, other in zip(a, b)]


def symbol(content, colors):
    """`{"Regular-M": {"width", "top", "bottom", "layers": [{"path", "level", "color"}]}}`. `colors` gives those of the system their names."""
    if b"<!ENTITY" in content:
        raise ValueError("it cannot be read")
    try:
        root = ElementTree.fromstring(content)
    except ElementTree.ParseError as error:
        raise ValueError(f"it cannot be read ({error})")
    tag = lambda element: element.tag.split("}")[-1] if isinstance(element.tag, str) else ""
    named = {element.get("id"): element for element in root.iter() if element.get("id")}
    styles = dict(re.findall(r"\.([\w:.-]+)\s*\{([^}]*)\}", " ".join(element.text or "" for element in root.iter() if tag(element) == "style")))

    def described(classes):
        layer = {}
        for name in (classes or "").split():
            if match := re.fullmatch(r"hierarchical-[0-9]+:(\w+)", name):
                layer["level"] = LEVELS.get(match.group(1), 0)
            elif match := re.fullmatch(r"multicolor-[0-9]+:([\w-]+)", name):
                fill = re.search(r"fill:\s*#([0-9a-fA-F]{6})\b", styles.get(name, ""))
                system = colors(match.group(1))
                if system:
                    layer["color"] = system
                elif match.group(1) in ("white", "black"):
                    layer["color"] = "#ffffff" if match.group(1) == "white" else "#000000"
                elif fill and match.group(1) != "tintColor":
                    layer["color"] = "#" + fill.group(1).lower()
        return layer

    def layers(element, around, found):
        around = multiplied(around, matrix(element.get("transform")))
        if tag(element) == "path" and element.get("d"):
            path = [(kind, [(around[0] * x + around[2] * y + around[4], around[1] * x + around[3] * y + around[5]) for x, y in points]) for kind, points in outline(element.get("d"))]
            found.append({**described(element.get("class")), "path": path})
        for inner in element:
            layers(inner, around, found)
        return found

    drawn = {}
    for weight in WEIGHTS:
        for scale in SCALES:
            name = f"{weight}-{scale}"
            if name in named and (found := layers(named[name], (1, 0, 0, 1, 0, 0), [])):
                drawn[name] = found
    if not drawn:
        raise ValueError("there is no drawing in it")

    def line(name, axis):
        return float(named[name].get(axis)) if name in named and named[name].get(axis) else None

    # The room that the drawing in the middle leaves at its sides is that of the others too, as far as they do not say their own.
    middle = next((name for name in ("Regular-M", "Regular-S", *drawn) if name in drawn and line(f"left-margin-{name}", "x1") is not None and line(f"right-margin-{name}", "x1") is not None), None)
    sides = (0, 0)
    if middle:
        box = bounds([layer["path"] for layer in drawn[middle]])
        factor = SCALES[middle[-1]]
        sides = ((box[0] - line(f"left-margin-{middle}", "x1")) / factor, (line(f"right-margin-{middle}", "x1") - box[2]) / factor)

    for name, found in drawn.items():
        box, factor = bounds([layer["path"] for layer in found]), SCALES[name[-1]]
        if box is None:
            raise ValueError(f"nothing is drawn in {name}")
        left, right = line(f"left-margin-{name}", "x1"), line(f"right-margin-{name}", "x1")
        if left is None or right is None:
            left, right = box[0] - sides[0] * factor, box[2] + sides[1] * factor
        base = line(f"Baseline-{name[-1]}", "y1")
        base = box[3] if base is None else base
        for layer in found:
            layer["path"] = [(kind, [(x - left, y - base) for x, y in points]) for kind, points in layer["path"]]
        # As one more drawing, so that what lies between two weights has what lies between their sizes.
        found.append({"path": [("M", [(right - left, 0)])]})

    # Some templates have only the lightest, the middle and the heaviest: the others lie between them.
    for scale in SCALES:
        known = [weight for weight in WEIGHTS if f"{weight}-{scale}" in drawn]
        for weight, value in WEIGHTS.items():
            lighter = [other for other in known if WEIGHTS[other] < value]
            heavier = [other for other in known if WEIGHTS[other] > value]
            if weight in known or not lighter or not heavier:
                continue
            a, b = lighter[-1], heavier[0]
            made = between(drawn[f"{a}-{scale}"], drawn[f"{b}-{scale}"], (value - WEIGHTS[a]) / (WEIGHTS[b] - WEIGHTS[a]))
            if made:
                drawn[f"{weight}-{scale}"] = made

    result = {}
    for name, found in drawn.items():
        *found, size = found
        box = bounds([layer["path"] for layer in found])
        written = lambda number: f"{number:.2f}".rstrip("0").rstrip(".").replace("-0", "0") if abs(number) < 0.005 else f"{number:.2f}".rstrip("0").rstrip(".")
        result[name] = {"width": round(size["path"][0][1][0][0], 2), "top": round(box[1], 2), "bottom": round(box[3], 2),
                        "layers": [{**{key: layer[key] for key in ("level", "color") if key in layer},
                                    "path": " ".join(kind + " ".join(written(number) for point in points for number in point) for kind, points in layer["path"])} for layer in found]}
    return result
