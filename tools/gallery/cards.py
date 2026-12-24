"""Docks Forever's picture cards (CurseForge page and gallery): 1120x560, four of them moving. See gallery.py.

A dock in a card is drawn with the game's own art in the measures of Dock.lua (dock(), drawer()), and the card says so;
the looks and the settings are crops of real screenshots. src/ keeps the crops. No character name may be in one.
"""
import os
import sys

sys.dont_write_bytecode = True
from PIL import Image

import game_art
from gallery import NOTE, ROOT, SHOTS, SRC, Film, card, crop, mouse, part, path, red, render

# ---- the world behind the docks: 505 x 370 of a screenshot, the character at CX of the card ----------------------------
CX = 770


def world(stamp, y, name, x=688):
    to = os.path.join(SRC, name + ".jpg")
    if os.path.exists(SHOTS % stamp):
        im = Image.open(SHOTS % stamp).convert("RGB").crop((x, y, x + 505, y + 370))
        im.resize((1515, 1110), Image.LANCZOS).save(to, quality=90, optimize=True)
    elif not os.path.exists(to):
        sys.exit("no screenshot for %s: %s" % (name, stamp))


for a in (("122026_113657", 385, "bg_manor"), ("121926_183904", 330, "bg_jungle"), ("122026_112502", 300, "bg_city"),
          ("121626_173801", 300, "bg_valley"), ("120826_195319", 330, "bg_beach"), ("121726_201052", 360, "bg_autumn")):
    world(*a)

# ---- icons: spell and item IDs, out of the installed game -----------------------------------------------------------------
SPELLS = dict(attack=6603, frostbolt=116, fireball=133, shield=17, wall=871, smith=2018, herbs=2383, conjure=5504)
ITEMS = dict(heal=13446, heal2=3928, mana=13444, bandage=14530, soup=13931, squid=13928, dumpling=20452, tuber=18254, steak=18045,
             water=8079, carrot=11122, reed=12930, hand=11815, beast=13968, flask=20130, oil=20749, stone=12404, poison=8928,
             bomb=15993, wolf=18796, scroll=10309, soul=16896, yeti=15778, arcane=17020)
game_art.save(SPELLS, ITEMS, {
    "ui_dockbg": "heavybronze-frame-background-c60", "ui_brl": "heavybronze-horz-cornerbracket-tl-c60-2x",
    "ui_brr": "heavybronze-horz-cornerbracket-tr-c60-2x", "ui_empty": "ui-hud-actionbar-iconframe-slot-c60-2x",
    "ui_worn": "ui-hud-actionbar-iconframe-border-2x", "ui_action": "ui-hud-actionbar-iconframe-c60-2x"})


def files():
    """What has no atlas name: the drawer's arrow, the worn mark in its green, the game's Edit Mode boxes"""
    need = ["ui_up", "ui_down", "edit_blue", "edit_yellow"]
    if all(os.path.exists(os.path.join(SRC, n + ".png")) for n in need + ["ui_green"]):
        return
    c = game_art.Casc("wowf")
    of = game_art.atlases(c)
    for n, f in (("ui_up", "Up"), ("ui_down", "Down")):
        game_art.picture(c.get("Interface\\Buttons\\UI-ScrollBar-Scroll%sButton-Up.blp" % f)).save(os.path.join(SRC, n + ".png"))
    im = Image.open(os.path.join(SRC, "ui_worn.png")).convert("RGBA")
    r, g, b, a = im.split()
    Image.merge("RGBA", [r.point(lambda v: v // 10), g, b.point(lambda v: v // 10), a.point(lambda v: v * 9 // 10)]).save(os.path.join(SRC, "ui_green.png"))
    for name, kind in (("edit_blue", "highlight"), ("edit_yellow", "selected")):
        def piece(n):
            f, *box = of[n % ("editmode-actionbar-%s-nineslice" % kind)]
            return game_art.picture(c.get(f)).crop(box)
        out, corner = Image.new("RGBA", (48, 48)), piece("%s-corner")
        for x, y, p in ((0, 0, corner), (32, 0, corner.transpose(Image.FLIP_LEFT_RIGHT)), (0, 32, corner.transpose(Image.FLIP_TOP_BOTTOM)),
                        (32, 32, corner.transpose(Image.ROTATE_180)), (16, 0, piece("_%s-edgetop")), (16, 32, piece("_%s-edgebottom")),
                        (0, 16, piece("!%s-edgeleft")), (32, 16, piece("!%s-edgeright")), (16, 16, piece("%s-center"))):
            out.paste(p, (x, y))
        out.save(os.path.join(SRC, name + ".png"))


files()

# ---- crops of real docks and windows -----------------------------------------------------------------------------------
LOOKS = [("horde", "121326_113228", (1380, 860, 1795, 940), "Horde"), ("gryphon", "121326_114222", (1345, 862, 1855, 932), "The bar of 2004"),
         ("vehicle", "121326_111805", (1500, 872, 1900, 945), "Siege vehicle"), ("organic", "121326_111600", (1510, 880, 1910, 955), "Natural vehicle"),
         ("pet", "121326_112359", (1385, 862, 1765, 930), "Pet battle"), ("forever", "121526_121705", (1620, 905, 1910, 972), "Forever")]
for k, stamp, box, _ in LOOKS:
    crop(stamp, box, "look_" + k)


def keys():
    """The Keys tab: its header and the rows with keys on them (the trinkets' rows have changed since this screenshot)"""
    im = Image.open(os.path.join(ROOT, "media", "settings_5_keys.png")).convert("RGB")
    head, rows = im.crop((28, 117, 580, 142)), im.crop((28, 405, 580, 523))
    out = Image.new("RGB", (552, head.height + rows.height))
    out.paste(head, (0, 0))
    out.paste(rows, (0, head.height))
    out.save(os.path.join(SRC, "set_keys.png"))


keys()


# ---- a dock as Dock.lua lays it out: its sizes in the addon's pixels, k times as big in the card -------------------------
SIZE, GAP, PAD, POP, WIDE = 36, 4, 8, 6, 13  # WIDE: between two groups, their divider in the middle


def box(name, x, y, w, h, style=""):
    return '<img class=abs src=%s.png style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;%s">' % (name, x, y, w, h, style)


def panel(x, y, w, h, k, brackets=False):
    out = ('<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:url(ui_dockbg.png) center/100%% 100%%"></div>'
           '<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;border:%.1fpx solid #0000;border-image:url(ui_frame.png) 40 stretch;filter:drop-shadow(0 5px 8px #000a)"></div>'
           % (x + 3 * k, y + 3 * k, w - 6 * k, h - 6 * k, x - 3 * k, y - 3 * k, w + 6 * k, h + 6 * k, 13 * k))
    if brackets:
        out += box("ui_brl", x - 3 * k, y - 3 * k, 28 * k, 28 * k) + box("ui_brr", x + w - 25 * k, y - 3 * k, 28 * k, 28 * k)
    return out


def face(name, x, y, k, count="", key="", worn=False, dim=False, frame="ui_slot"):
    """One button at x, y: the icon's middle shows (63 % of the button), the game's frame around it"""
    z = SIZE * k
    out = box("ui_empty", x, y, z, z)
    if name and frame == "ui_action":  # the game's action bars show the whole icon
        out += '<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;border-radius:%.1fpx;background:url(%s.png) center/cover"></div>' % (x + z * .05, y + z * .05, z * .9, z * .9, 3 * k, name)
    elif name:
        w = z * .63
        out += ('<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;border-radius:%.1fpx;background:url(%s.png) center/%.1fpx;%s"></div>'
                % (x + (z - w) / 2, y + (z - w) / 2, w, w, 2 * k, name, z * 54 / 64, "opacity:.4" if dim else ""))
    if worn:
        w = z * .63 * 1.13 / .85
        out += box("ui_green", x + (z - w) / 2, y + (z - w) / 2, w, w)
    out += box(frame, x, y, z, z)
    css = "position:absolute;color:#fff;-webkit-text-stroke:%.1fpx #000;paint-order:stroke fill;" % (2.4 * k)
    if count:
        out += '<div style="%sfont:%.1fpx/1 Number;right:%.1fpx;top:%.1fpx">%s</div>' % (css, 14.5 * k, 1120 - x - z + 4 * k, y + z - 18 * k, count)
    if key:
        out += '<div style="%sfont:%.1fpx/1 Number;right:%.1fpx;top:%.1fpx">%s</div>' % (css, 11.5 * k, 1120 - x - z + 4 * k, y + 4 * k, key)
    return out


def arrow(x, y, k, opened=False):
    return box("ui_down" if opened else "ui_up", x - 4 * k, y - 4 * k, 16 * k, 16 * k)


def dock(x, y, k, slots, upright=False, opened=None, brackets=None):
    """slots: dicts of face(), and arrow=True for one with a drawer. Gives the HTML and where each slot is."""
    step, n = SIZE + WIDE, len(slots)
    long, thick = (2 * PAD + n * step - WIDE) * k, (2 * PAD + SIZE) * k
    out = panel(x, y, thick if upright else long, long if upright else thick, k, not upright if brackets is None else brackets)
    at = []
    for i, s in enumerate(slots):
        s = dict(s)
        a = s.pop("arrow", True)
        d = (PAD + i * step) * k
        sx, sy = (x + PAD * k, y + d) if upright else (x + d, y + PAD * k)
        if i:
            m = d - WIDE / 2 * k
            out += ('<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:#9e784573"></div>'
                    % ((x + PAD * k, y + m, SIZE * k, k) if upright else (x + m, y + (PAD - 1) * k, k, (SIZE + 2) * k)))
        out += face(x=sx, y=sy, k=k, **s) + (arrow(sx, sy, k, opened == i) if a else "")
        at.append((sx, sy))
    return out, at


def drawer(sx, sy, k, slots, alpha=1):
    """The drawer over the slot at sx, sy, its first button nearest to it"""
    n = len(slots)
    h = (2 * POP + n * (SIZE + GAP) - GAP) * k
    x, y = sx - POP * k, sy - PAD * k - h
    out, at = panel(x, y, (2 * POP + SIZE) * k, h, k), []
    for i, s in enumerate(slots):
        by = sy - (PAD + POP + SIZE + i * (SIZE + GAP)) * k
        out += face(x=sx, y=by, k=k, **s)
        at.append((sx, by))
    return ('<div class=abs style="inset:0;opacity:%.2f">%s</div>' % (alpha, out) if alpha > 0 else ""), at


def size(n, k):
    return (2 * PAD + n * (SIZE + WIDE) - WIDE) * k


def S(name, count="", **more):
    return dict(name=name, count=str(count), **more)


def say(text, y=52, x=CX, w=560, size=29):
    return '<div class="abs lab" style="left:%dpx;top:%dpx;width:%dpx;text-align:center;font-size:%dpx;z-index:4;text-shadow:0 2px 4px #000,0 0 10px #000">%s</div>' % (x - w / 2, y, w, size, text)


def held(name, x, y, k):
    """An icon on the pointer while it is dragged"""
    z = SIZE * k * .8
    return '<div class=abs style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;background:url(%s.png) center/cover;box-shadow:0 0 0 2px #000,0 5px 10px #000b"></div>' % (x + 20, y + 22, z, z, name)


C = {}

# ---- cards -------------------------------------------------------------------------------------------------------------
LOGO = '<img src=../../../media/DocksForever_logo.png style="display:block;width:330px;height:330px;margin:-50px 0 -10px 4px;mix-blend-mode:screen;mask-image:linear-gradient(90deg,#0000 2%,#000 14%,#000 86%,#0000 98%),linear-gradient(#0000 6%,#000 16%,#000 95%,#0000);mask-composite:intersect">'
FOOD = [S("soup", 8), S("squid", 5), S("dumpling", 5), S("tuber", 6)]


def hero():
    k = 1.6
    x, y = 1054 - size(6, k), 414
    bar, at = dock(x, y, k, [S("heal", 5), S("mana", 4), S("bomb", 10), S("soup", 8), S("wolf"), S("scroll", 5)], opened=3)
    pop, _ = drawer(at[3][0], at[3][1], k, FOOD)
    return bar + pop


C["01_hero"] = card("One click away", "Potions, food, trinkets, spells and mounts, on docks that look like the game.", "For all nine classes.",
                    scene="bg_manor.jpg", art=hero(), note=NOTE).replace("<h1>", LOGO + '<h1 style="font-size:46px">')


def drawers(t):
    """The arrow opens the drawer; Shift + drag swaps the one on the dock; the arrow closes it"""
    k = 1.75
    x, y = CX - size(5, k) / 2, 402
    swapped, back = t >= 4.3, part(t, 7.0, 7.4)
    if t >= 7.0:
        swapped = back < .5
    food = [dict(s) for s in FOOD]
    top = "squid" if swapped else "soup"
    if swapped:
        food[0], food[1] = food[1], food[0]
    shown = part(t, 1.5, 1.65) * (1 - part(t, 5.9, 6.05))
    bar, at = dock(x, y, k, [S("heal", 5), S("mana", 4), S(top, food[0]["count"]), S("oil", 2), S("wolf")], opened=2 if shown > .5 else None)
    pop, cells = drawer(at[2][0], at[2][1], k, food, shown)
    ax, ay = at[2][0] + 3 * k, at[2][1] + 5 * k
    fx, fy = cells[1][0] + 20 * k, cells[1][1] + 20 * k
    dx, dy = at[2][0] + 20 * k, at[2][1] + 20 * k
    mx, my = path(t, [(0, 1000, 330), (.4, 1000, 330), (1.3, ax, ay), (1.9, ax, ay), (2.8, fx, fy), (3.2, fx, fy), (4.2, dx, dy), (4.7, dx, dy), (5.5, ax, ay), (6.1, ax, ay), (7.1, 1000, 330)])
    words = "1. Click the small arrow" if t < 1.9 else "2. Shift + drag one onto the dock" if t < 4.3 else "Now it is the one on the dock" if t < 5.6 else "3. The arrow closes it" if t < 7 else ""
    out = bar + pop + say(words)
    if 3.1 < t < 4.3:
        out += held("squid", mx, my, k)
    return card("The rest in a drawer", "The best one is on the dock. The others open above it, in a fight too.", "Out of a fight you choose which one stays out.",
                scene="bg_jungle.jpg", light=1.25, art=out + mouse(mx, my, 52), note=NOTE)


C["02_drawers"] = Film(drawers, 7.6, 3.7, fps=10)

KINDS = [("heal", "Healing"), ("bandage", "Bandages"), ("mana", "Mana"), ("soup", "Buff food"), ("water", "Water"), ("reed", "Trinkets"),
         ("soul", "Class items"), ("attack", "Attack"), ("fireball", "Offense"), ("wall", "Defense"), ("poison", "Poisons, oils"),
         ("bomb", "Explosives"), ("wolf", "Mounts"), ("scroll", "Scrolls"), ("smith", "Professions"), ("yeti", "Quest items")]


def shelf(i):
    x, y, k = 77 + (i % 8) * 122, 204 + (i // 8) * 146, 2.4
    return (face(KINDS[i][0], x + (112 - SIZE * k) / 2, y, k)
            + '<div class="abs lab" style="left:%dpx;top:%dpx;width:126px;text-align:center;font-size:21px;white-space:nowrap">%s</div>' % (x - 7, y + 94, KINDS[i][1]))


C["03_shelves"] = card("A place for everything", "It fills itself from your bags, your spellbook and your mounts.", kind="top", note=NOTE,
                       art="".join(shelf(i) for i in range(16)))


def change(n, a, ra, b, rb, title, text):
    x, k = 62 + n * 340, 3
    z = SIZE * k
    def one(name, words, bx):
        return face(name, bx, 194, k, frame="ui_action") + '<div class="abs lab" style="left:%.0fpx;top:310px;width:150px;text-align:center;font-size:23px">%s</div>' % (bx + z / 2 - 75, words)
    return (one(a, ra, x + 22) + one(b, rb, x + 316 - 22 - z)
            + '<img class=abs src=ui_right.png style="left:%.0fpx;top:231px;width:34px;height:34px">' % (x + 158 - 17)
            + '<div class=abs style="left:%dpx;top:366px;width:316px;text-align:center"><div class="lab gold" style="font-size:29px">%s</div><div class=lab style="font-size:23px;margin-top:8px">%s</div></div>' % (x, title, text))


game_art.save({}, {}, {"ui_right": "common-icon-forwardarrow"})
C["04_action_bars"] = card("Bars that keep up", "The spells and potions on your action bars stay the best you have.", kind="top", note=NOTE,
    art=change(0, "frostbolt", "Rank 8", "frostbolt", "Rank 9", "You learn a rank", "The spell on your bar moves up to it.")
    + change(1, "heal2", "Superior", "heal", "Major", "You find a better one", "Food, water and potions too.")
    + change(2, "frostbolt", "Rank 9", "frostbolt", "Rank 4", "Alt + mouse wheel", "A lower rank when mana runs low."))


def worn_frame():
    """The trinket just put on, as Dock.showWorn draws it: its icon behind the hole of one of the game's frames"""
    to = os.path.join(SRC, "ui_worn_green.png")
    if not os.path.exists(to):
        art = game_art.picture(game_art.Casc("wowf").get(1466424)).convert("RGBA").resize((768, 384), Image.LANCZOS)
        icon = Image.open(os.path.join(SRC, "carrot.png")).convert("RGB")
        w = icon.width
        im = Image.new("RGBA", art.size)
        im.paste(icon.crop((int(w * .07), int(w * .07), int(w * .93), int(w * .93))).resize((147, 147), Image.LANCZOS), (315, 123))
        im.alpha_composite(art)
        im.save(to)


worn_frame()


def trinkets(t):
    """A slot's drawer, a click on a trinket: it goes in that slot, shows in the middle of the screen, the drawer closes"""
    k, WX = 1.9, 655
    x, y = CX + 90, 392
    on = 2.95 <= t < 6.6
    shown = part(t, 1.5, 1.65) * (1 - part(t, 2.95, 3.05))
    bar, at = dock(x, y, k, [S("carrot" if on else "reed", worn=True), S("hand", worn=True)], opened=0 if shown > .5 else None)
    pop, cells = drawer(at[0][0], at[0][1], k, [S("carrot"), S("beast"), S("flask")], shown)
    ax, ay = at[0][0] + 3 * k, at[0][1] + 5 * k
    cx, cy = cells[0][0] + 20 * k, cells[0][1] + 20 * k
    mx, my = path(t, [(0, 1010, 330), (.4, 1010, 330), (1.3, ax, ay), (1.9, ax, ay), (2.6, cx, cy), (3.3, cx, cy), (4.3, 1010, 330)])
    words = "1. Click the arrow" if t < 1.8 else "2. Click a trinket" if t < 2.95 else "You wear it" if t < 6.4 else ""
    out = bar + pop + say(words, x=WX, w=400)
    a = part(t, 3.05, 3.15) * (1 - part(t, 5.6, 6.1))  # 2.5 seconds, then half a second to fade
    if a > 0:
        out += ('<div class=abs style="left:%dpx;top:78px;width:460px;text-align:center;opacity:%.2f"><img src=ui_worn_green.png style="display:block;width:460px;height:230px">'
                '<div class=name style="font-size:30px;margin-top:-30px;color:#1eff00;-webkit-text-stroke:4px #000;paint-order:stroke fill">Carrot on a Stick</div></div>' % (WX - 230, a))
    return card("Swap a trinket", "Each slot has its own drawer. Click one, and you wear it.", "It shows in one of the game’s own frames, in the color of its quality.",
                scene="bg_beach.jpg", light=1.15, art=out + mouse(mx, my, 52), note=NOTE)


C["05_trinkets"] = Film(trinkets, 7, 3.9, fps=10)

ROWS = [("Warrior", "#c79c6e", "Shouts, Shield Block and Shield Wall, sharpening stones, Strength food"),
        ("Paladin", "#f58cba", "Blessings, auras, Symbol of Kings, your own warhorse"),
        ("Hunter", "#abd473", "Auto Shot, aspects, the food your pet eats, Agility food"),
        ("Rogue", "#fff569", "Poisons: left click for the off hand, right click for the main hand"),
        ("Priest", "#ffffff", "Fortitude, Inner Fire, Power Word: Shield, your candles counted"),
        ("Shaman", "#3f8cff", "Lightning Shield, weapon imbues, totems, your Ankhs counted"),
        ("Mage", "#69ccf0", "Armors, conjured water and food, mana gems, runes"),
        ("Warlock", "#a796e0", "Demon Armor, Healthstone, Soulstone, your Soul Shards counted"),
        ("Druid", "#ff7d0a", "Mark of the Wild, Thorns, Barkskin, seeds for Rebirth")]
C["06_classes"] = card("It knows your class", "Your spells at their highest rank, your food, your stones and reagents.", kind="top", scene="bg_city.jpg",
    art='<div class=abs style="left:90px;top:176px;width:940px">' + "".join(
        '<div class=row style="height:37px;border-top:1px solid #a07c3a55;font-size:25px;white-space:nowrap;text-shadow:0 2px 4px #000"><img src=%s.png style="width:28px;height:28px;margin-right:14px"><span style="width:130px;color:%s">%s</span><span>%s</span></div>'
        % (n, c, n, w) for n, c, w in ROWS) + '</div>')


def quest(t):
    """Focus a quest in the tracker: its item comes onto a bar of its own"""
    menu = part(t, 1.45, 1.55) * (1 - part(t, 2.85, 2.95))
    bar = part(t, 2.9, 3.05) * (1 - part(t, 5.9, 6.2))
    focus = 2.85 < t < 6.05
    qx, qy = 770, 122
    mx, my = path(t, [(0, 1010, 400), (.4, 1010, 400), (1.3, 930, 140), (1.8, 930, 140), (2.5, 985, 204), (3.2, 985, 204), (4.2, 1010, 400)])
    out = ('<div class=abs style="left:%dpx;top:%dpx;width:300px;font:23px/1.35 Name;text-shadow:1px 2px 0 #000,0 0 6px #000"><div style="color:%s">Are We There, Yeti?</div><div style="color:#ccc;font-size:20px">- Scare Legacki: 0/1</div></div>'
           % (qx, qy, "#ffe680" if focus else "#d1a800"))
    if menu > 0:
        out += ('<div class="plate abs" style="left:890px;top:186px;width:160px;padding:12px 0 12px 22px;opacity:%.2f"><div class=abs style="inset:4px;background:#120d09;z-index:-2"></div><div style="font:22px/1.2 Name;color:#fff;text-shadow:1px 2px 0 #000">Focus</div></div>' % menu)
    if bar > 0:
        k = 2.3
        w = (2 * PAD + SIZE) * k
        b, _ = dock(600 - w / 2, 370, k, [S("yeti", arrow=False)], brackets=False)
        out += '<div class=abs style="inset:0;opacity:%.2f">%s</div>' % (bar, b)
    words = "1. Right click a quest" if t < 1.6 else "2. Choose Focus" if t < 2.9 else "Its item comes onto a bar" if t < 6 else ""
    return card("Quest items, when needed", "Focus a quest, and the item you use for it gets a bar of its own.", "No quest in focus, no bar. Using the item picks its quest too.",
                scene="bg_autumn.jpg", light=1.6, art=out + say(words) + mouse(mx, my, 52), note=NOTE)


C["07_quest"] = Film(quest, 6.8, 4.3, fps=10)

MENU = ["Options", "AddOns", "Edit Mode", "Support", "Macros"]


def edit(t):
    """Esc, Edit Mode, drag the dock until it snaps, Save"""
    menu = part(t, .3, .5) * (1 - part(t, 1.75, 1.95))
    on = part(t, 1.9, 2.1) * (1 - part(t, 5.95, 6.2))
    k = 1.35
    w, h = size(4, k), (2 * PAD + SIZE) * k
    q = part(t, 3.0, 4.2)
    away = part(t, 7.7, 8.1)
    x0, y0, x1, y1 = 500, 430, CX - w / 2, 372
    x, y = x0 + (x1 - x0) * q, y0 + (y1 - y0) * q
    if t > 7.9:
        x, y = x0, y0
    fade = 1 - away if t < 7.9 else part(t, 7.9, 8.1)
    mx, my = path(t, [(0, 930, 330), (.5, 930, 330), (1.4, CX + 40, 257), (2.0, CX + 40, 257), (2.8, x0 + 60, y0 + 40), (3.0, x0 + 60, y0 + 40), (4.2, x1 + 60, y1 + 40),
                      (4.6, x1 + 60, y1 + 40), (5.4, 985, 103), (5.9, 985, 103), (6.9, 930, 330)])
    out = ""
    if on > 0:
        out += '<div class=abs style="left:380px;top:9px;width:731px;height:542px;opacity:%.2f;mask-image:linear-gradient(90deg,#0000,#000 25%%);background:repeating-linear-gradient(90deg,#fff5 0 1px,#0000 1px 52px) 26px 0,repeating-linear-gradient(#fff5 0 1px,#0000 1px 52px) 0 29px"></div>' % on
        if 4.0 < t < 4.6:
            out += '<div class=abs style="left:%dpx;top:9px;width:2px;height:542px;background:#f00"></div>' % CX
    bar, _ = dock(x, y, k, [S("heal", 5), S("mana", 4), S("soup", 8), S("wolf")])
    out += '<div class=abs style="inset:0;opacity:%.2f">%s</div>' % (fade, bar)
    tall, _ = dock(1010, 218, .95, [S("attack"), S("frostbolt"), S("shield"), S("scroll", 5)], upright=True)
    pair, _ = dock(925, 430, k, [S("hand", worn=True), S("reed", worn=True)])
    out += tall + pair
    if on > 0:
        def frame(bx, by, bw, bh, kind, words):
            return ('<div class="abs name" style="left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;border:16px solid #0000;border-image:url(edit_%s.png) 16 fill stretch;display:grid;place-items:center;font-size:20px;white-space:nowrap;text-shadow:1px 2px 0 #000;opacity:%.2f">%s</div>'
                    % (bx - 5, by - 5, bw + 10, bh + 10, kind, on, words))
        out += frame(x, y, w, h, "yellow" if t > 2.85 else "blue", "Docks Forever") + frame(1010, 218, 52 * .95, size(4, .95), "blue", "") + frame(925, 430, size(2, k), h, "blue", "")
        out += ('<div class="plate abs" style="left:800px;top:34px;width:260px;height:102px;text-align:center;padding-top:12px;opacity:%.2f"><div class=name style="font-size:21px;margin-bottom:7px">HUD Edit Mode</div>%s</div>'
                % (on, red("Save", 42, 5.55 < t < 5.8, "width:190px")))
    if menu > 0:
        out += ('<div class="plate abs" style="left:%dpx;top:104px;width:270px;padding:16px 0 14px;text-align:center;opacity:%.2f"><div class=abs style="inset:5px;background:#120d09cc;z-index:-2"></div><div class="name gold" style="font-size:22px;margin-bottom:8px">Game Menu</div>%s</div>'
                % (CX - 135, menu, "".join('<div style="height:49px">%s</div>' % red(m, 45, m == "Edit Mode" and 1.5 < t < 1.75, "width:220px") for m in MENU)))
    words = "1. Esc, then Edit Mode" if t < 1.95 else "2. Drag the dock, it snaps" if t < 4.6 else "3. Save" if t < 6 else "It stays there" if t < 7.7 else ""
    out += say(words, y=46, x=CX if t < 1.95 or t >= 6 else 610, w=400, size=28)
    return card("Up to four docks", "Put each one where you want it, in the game’s own Edit Mode.", "Lying or standing, one to four rows, each with its own size.",
                scene="bg_valley.jpg", light=.72, art=out + mouse(mx, my, 54), note=NOTE)


C["08_docks"] = Film(edit, 8.2, 3.7, fps=10)

C["09_warnings"] = card("Before your food runs out", "A line in the middle of your screen, with the food to eat.", "The same for your sleeping bag’s Well-Rested.",
    scene="bg_city.jpg", light=1.25, note=NOTE,
    art='<div class="abs name" style="left:%dpx;top:92px;width:600px;text-align:center;font-size:44px;line-height:1.25;color:#ff991a;-webkit-text-stroke:5px #000;paint-order:stroke fill">Well Fed ends in 1 min<br>Eat: Nightfin Soup</div>' % (CX - 300)
    + dock(CX - size(4, 1.6) / 2, 414, 1.6, [S("heal", 5), S("mana", 4), S("soup", 8), S("wolf")])[0])


def look(i):
    k, _, _, name = LOOKS[i]
    w, h = Image.open(os.path.join(SRC, "look_%s.png" % k)).size
    f = min(450 / w, 82 / h)
    w, h = int(w * f), int(h * f)
    x, y = 72 + (i % 2) * 496, 178 + (i // 2) * 116
    return ('<img class="shot abs" src=look_%s.png style="left:%dpx;top:%dpx;width:%dpx;height:%dpx;border-width:9px">' % (k, x + (480 - w - 18) / 2, y, w + 18, h + 18))


C["10_looks"] = card("23 looks", "From the dwarven bar of 2004 to Midnight, all in the game’s own art.", kind="top", scene="bg_jungle.jpg",
                     art="".join(look(i) for i in range(len(LOOKS))))

C["11_settings"] = card("A key for each", "One key uses what is on the dock, another opens its drawer.", "Every character has its own docks and settings.", note=NOTE,
    art=dock(CX - 10 - size(5, 1.9) / 2, 92, 1.9, [S("heal", 5), S("bomb", 10, key="S-G"), S("wolf", key="S-H"), S("scroll", 5), S("smith")])[0]
    + '<img class="shot abs" src=set_keys.png style="left:458px;top:268px;width:596px;height:180px;border-width:12px">')

render(C)
