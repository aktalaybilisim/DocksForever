"""Docks Forever's picture cards (CurseForge page and gallery). See gallery.py.

Every game picture is a crop of a real screenshot; src/ keeps the crops. No character name may be in one.
"""
import os
import sys

sys.dont_write_bytecode = True
from PIL import Image

from gallery import ALL, DARK, HERO, LEFT, NOTE, ROOT, SRC, TOP, crop, cut, page, render, scene

# ---- crops -------------------------------------------------------------------------------------------------------
scene("121526_134310", (480, 60, 1560, 667), "bg_forest")
scene("120826_195319", (90, 40, 1180, 653), "bg_beach")
scene("120626_120453", (300, 60, 1480, 723), "bg_path")
scene("121526_123848", (300, 170, 1250, 704), "bg_dune")
scene("120626_121953", (440, 40, 1250, 496), "bg_camp")

# a dock with its food drawer open; one with its spell drawer; one with its trinket drawer
cut("120526_021149", (1168, 444, 1774, 768), "dock_food", [(1407, 446, 1463, 699), (1170, 702, 1202, 720), (1738, 702, 1772, 720), (1173, 708, 1767, 767)])
cut("120726_204905", (1634, 676, 1920, 970), "dock_spells", [(1699, 678, 1749, 907), (1637, 909, 1667, 925), (1890, 909, 1920, 925), (1641, 915, 1916, 968)])
cut("121526_134310", (1622, 812, 1906, 970), "dock_trinkets", [(1629, 814, 1679, 909), (1624, 911, 1652, 926), (1875, 911, 1904, 926), (1628, 918, 1900, 970)])
crop("121526_121749", (441, 729, 495, 1059), "dock_tall")
crop("121526_134310", (1384, 911, 1920, 1074), "two_docks")
cut("121526_010530", (1694, 861, 1837, 913), "quest_bar", [(1694, 861, 1837, 911), (1706, 911, 1837, 913)])

S = "121526_134310"
SLOTS = {  # one slot of a dock each, with its frame
    "trinket": (S, 1632, 924), "class": (S, 1688, 924), "mount": ("120526_021149", 1655, 716, 43),
    "scroll": (S, 1799, 924), "prof": (S, 1854, 924), "attack": (S, 1400, 989), "strike": (S, 1456, 989),
    "guard": (S, 1511, 989), "heal": ("121526_121749", 447, 791), "bandage": ("121526_121749", 447, 846),
    "mana": ("121526_121749", 447, 901), "water": ("121526_121749", 447, 1011),
    "food": ("120526_021149", 1412, 716, 43), "weapon": ("120526_021149", 1534, 716, 43),
    "bomb": ("121226_155222", 1499, 965, 37), "quest": ("121526_010530", 1701, 867),
}
for k, v in SLOTS.items():
    z = v[3] if len(v) > 3 else 40
    crop(v[0], (v[1], v[2], v[1] + z, v[2] + z), "slot_" + k, (160, 160))

# buttons of the game's action bars: Frostbolt on key 2, a healing potion and the next better one
for k, (stamp, x, y) in {"frost": ("121526_125745", 724, 1033), "pot1": ("121026_073910", 819, 932),
                         "pot2": ("120626_115607", 867, 933)}.items():
    crop(stamp, (x, y, x + 44, y + 44), "slot_" + k, (176, 176))

LOOKS = [
    ("forever", "121526_121705", (1620, 905, 1910, 972), "Forever", "WoW Forever’s own interface"),
    ("horde", "121326_113228", (1380, 860, 1795, 940), "Horde", "with the game’s wyverns"),
    ("gryphon", "121326_114222", (1345, 862, 1855, 932), "Main bar with gryphons", "2004, the dwarven bar"),
    ("vehicle", "121326_111805", (1500, 872, 1900, 945), "Siege vehicle", "Wrath of the Lich King"),
    ("organic", "121326_111600", (1510, 880, 1910, 955), "Natural vehicle", "Wrath of the Lich King"),
    ("pet", "121326_112359", (1385, 862, 1765, 930), "Pet battle", "Mists of Pandaria"),
]
for k, stamp, box, _, _ in LOOKS:
    crop(stamp, box, "look_" + k)

crop("121426_205024", (640, 270, 1190, 525), "set_general")
crop(os.path.join(ROOT, "media", "settings_5_keys.png"), (26, 115, 598, 380), "set_keys")


# ---- cards -------------------------------------------------------------------------------------------------------
def pic(name, k, x, y, more=""):
    """A cut-out, k times its size."""
    w, h = Image.open(os.path.join(SRC, name + ".png")).size
    return ('<img class=abs src=%s.png style="left:%dpx;top:%dpx;width:%dpx;height:%dpx;'
            'filter:drop-shadow(0 14px 26px #000c);%s">' % (name, x, y, w * k, h * k, more))


def slot(k, z):
    return '<img src=slot_%s.png style="width:%dpx;height:%dpx;border-radius:%dpx;box-shadow:0 8px 24px #000b">' % (k, z, z, z // 8)


CORNERS = "clip-path:polygon(9px 0,calc(100% - 9px) 0,100% 9px,100% calc(100% - 9px),calc(100% - 9px) 100%,9px 100%,0 calc(100% - 9px),0 9px)"
C = {}

C["01_hero"] = page("bg_beach", HERO, '''
<img class="abs logo" src=../../../media/DocksForever_logo.png style="left:56px;top:24px;width:620px">
<div class=abs style="left:96px;top:676px;width:1500px"><h1>Everything you use, one click away</h1>
<p class=s style="width:1300px">Potions, food, trinkets, spells, mounts and scrolls on docks that look like a part of the game. The best one is out, the rest wait in a drawer.</p></div>
''' + pic("dock_food", 1.8, 790, 60))

C["02_drawers"] = page("bg_forest", LEFT, '''<div class=in><div style="width:800px"><h1>The best one out, the rest in its drawer</h1>
<p class=s>A dock has one button for each kind of thing you use. A click uses it.</p>
<p class=s>The small arrow on its corner opens the drawer with all the others, in a fight too.</p>
<p class=s>Shift + drag puts the one you want on the dock.</p></div></div>''' + pic("dock_spells", 3, 980, 120))

KINDS = [("heal", "Healing"), ("bandage", "Bandages"), ("mana", "Mana"), ("food", "Buff food"), ("water", "Water"),
         ("trinket", "Trinkets"), ("class", "Class items"), ("attack", "Attack"), ("strike", "Offense"),
         ("guard", "Defense"), ("weapon", "Poisons, oils"), ("bomb", "Explosives"), ("mount", "Mounts"),
         ("scroll", "Scrolls"), ("prof", "Professions"), ("quest", "Quest items")]
C["03_shelves"] = page("bg_dune", DARK, '''<div class=in><h1>A place for everything you use</h1>
<p class=s style="width:1640px">It reads your bags, your spellbook and your mounts and fills the docks by itself. Keep the shelves you want, turn off the rest.</p></div>
<div class=abs style="left:96px;top:400px;width:1728px;display:grid;grid-template-columns:repeat(8,216px);gap:54px 0">'''
    + "".join('<div style="text-align:center">%s<div class=lab style="margin-top:16px">%s</div></div>' % (slot(k, 132), n) for k, n in KINDS)
    + '</div>')

def step(a, ra, b, rb, t, s):
    arrow = '<span style="font-size:70px;color:#ffd24a;text-shadow:0 2px 6px #000">&rarr;</span>'
    one = lambda k, r: '<div style="text-align:center">%s<div class=lab style="margin-top:12px">%s</div></div>' % (slot(k, 150), r)
    return ('<div style="width:520px"><div class=row style="gap:26px">%s%s%s</div><div class=h2 style="margin-top:34px">%s</div>'
            '<div class=lab style="margin-top:10px">%s</div></div>' % (one(a, ra), arrow, one(b, rb), t, s))
C["04_action_bars"] = page("bg_path", ALL, '''<div class=in><h1>Your action bars keep up by themselves</h1>
<p class=s style="width:1640px">No more going through your bars after every visit to the trainer.</p></div>
<div class="abs row" style="left:96px;top:400px;width:1728px;justify-content:space-between;align-items:flex-start">'''
    + step("frost", "Rank 8", "frost", "Rank 9", "You learn a new rank", "The spell on your action bar moves up to it. A lower rank you chose stays.")
    + step("pot1", "before", "pot2", "now", "You find a better one", "Food, water, healing and mana potions on your bars become the best in your bags.")
    + step("frost", "Rank 9", "frost", "Rank 4", "Alt + mouse wheel", "Over a spell on your bar: a lower rank when mana runs low, and back up again.")
    + '</div>' + NOTE)

C["05_trinkets"] = page("bg_beach", LEFT, '''<div class=in><div style="width:800px"><h1>Every trinket, two clicks</h1>
<p class=s>The trinkets in your bags are in the drawer too. The first click puts one on, the next one uses it.</p>
<p class=s>Each keeps its place, so your hand finds it without looking.</p>
<p class=s>Or have a trinket bar: all of them side by side on a dock of their own.</p></div></div>''' + pic("dock_trinkets", 3.1, 960, 270))

ROWS = [("Warrior", "#c79c6e", "Shouts, Shield Block and Shield Wall, sharpening stones, Strength food"),
        ("Paladin", "#f58cba", "Blessings, auras, Symbol of Kings, your own warhorse"),
        ("Hunter", "#abd473", "Auto Shot, aspects, the food your pet eats, Agility food"),
        ("Rogue", "#fff569", "Poisons: left click off hand, right click main hand. Thistle Tea"),
        ("Priest", "#ffffff", "Fortitude, Inner Fire, Power Word: Shield, candles"),
        ("Shaman", "#3d9bff", "Lightning Shield, weapon imbues, totems, Ankh"),
        ("Mage", "#69ccf0", "Armors, conjured water and food, mana gems, runes"),
        ("Warlock", "#a796e0", "Demon Armor, Healthstone, Soulstone, your Soul Shards counted"),
        ("Druid", "#ff8a2a", "Mark of the Wild, Thorns, Barkskin, Rebirth seeds")]
C["06_classes"] = page("bg_dune", DARK, '''<div class=in><h1>It knows your class</h1>
<p class=s style="width:1560px">Your spells come in at their highest rank, the best food for your class comes first, and your stones and reagents are counted.</p></div>
<div class=abs style="left:96px;top:400px;width:1728px">''' + "".join(
    '<div class=row style="height:66px;border-top:1px solid #a07c3a66"><span style="width:300px;font-size:38px;color:%s;text-shadow:0 2px 5px #000">%s</span>'
    '<span style="font-size:33px;text-shadow:0 2px 5px #000">%s</span></div>' % (c, n, t) for n, c, t in ROWS) + '</div>')

C["07_quest"] = page("bg_dune", LEFT, '''<div class=in><div style="width:840px"><h1>Quest items, only while you need them</h1>
<p class=s>Focus a quest and the items you use for it come onto a small bar of their own.</p>
<p class=s>No quest in focus, or nothing to use for it? Then there is no bar.</p>
<p class=s>Works with the game’s own quest tracker, the map and Questie.</p></div></div>''' + pic("quest_bar", 5, 1090, 400, CORNERS.replace("9px", "24px")))

C["08_docks"] = page("bg_forest", TOP, '''<div class=in><h1>Up to four docks, wherever you like</h1>
<p class=s style="width:1640px">Spells by your hand, potions in a column, the rest in the corner. Lying or standing, one row to four, each with its own size.</p></div>
<img class="shot abs" src=two_docks.png style="left:96px;top:470px;width:1440px">''' + pic("dock_tall", 1.75, 1660, 400, CORNERS))

C["09_warnings"] = page("bg_camp", "linear-gradient(180deg,#0d0805e0 0%,#0d080580 22%,#0d080514 40%,#0d0805d0 64%,#0d0805f0 100%)", '''<div class=in><h1>Told before Well Fed runs out</h1></div>
<div class=abs style="left:0;right:0;top:290px;text-align:center;font-size:84px;line-height:1.25;color:#ffa62b;text-shadow:0 4px 0 #000,0 0 18px #000,0 0 40px #000">Well Fed ends in 1 min<br>Eat: Nightfin Soup</div>
<div class="abs row" style="left:96px;top:700px;width:1728px;gap:70px;align-items:flex-start">'''
    + "".join('<div style="flex:1"><div class=h2>%s</div><div class=lab style="margin-top:12px">%s</div></div>' % x for x in (
        ("Food", "Before it ends, when it ends, and now and then while it is missing. It names the best food in your bags for your class."),
        ("Sleeping bag", "The same for the Well-Rested buff of your Cozy Sleeping Bag, three minutes before it ends."),
        ("Your own buffs", "While you have no armor, aura or aspect on you, its button on the dock glows. One click puts it back.")))
    + '</div>' + NOTE)

def fit(k, w=820, h=130):
    x, y = Image.open(os.path.join(SRC, "look_%s.png" % k)).size
    f = min(w / x, h / y)
    return int(x * f), int(y * f)
C["10_looks"] = page("bg_forest", DARK, '''<div class=in><h1>23 looks, drawn with the game’s own art</h1>
<p class=s style="width:1640px">From the dwarven bar of 2004 to Midnight, with gryphons, wyverns and engines at the ends if you like them.</p></div>'''
    + "".join('<div class=abs style="left:%dpx;top:%dpx;width:840px"><img class=shot src=look_%s.png style="width:%dpx;height:%dpx">'
              '<div style="margin-top:14px"><span style="font-size:36px;color:#ffd24a;text-shadow:0 2px 5px #000">%s</span>'
              '<span class="lab dim" style="margin-left:20px">%s</span></div></div>' % ((96 + (i % 2) * 900, 372 + (i // 2) * 228, k) + fit(k) + (n, t))
              for i, (k, _, _, n, t) in enumerate(LOOKS)))

C["11_settings"] = page("bg_forest", ALL, '''<div class=in><h1>Set up once, with keys if you like</h1>
<p class=s style="width:1640px">Every drawer can have two keys: one uses what is on the dock, one opens the drawer. Each character has its own docks and settings.</p></div>
<div class=abs style="left:96px;top:450px;width:840px"><img class=shot src=set_general.png style="width:840px"><div class=lab style="margin-top:26px;font-size:34px">What the dock and your action bars do</div></div>
<div class=abs style="left:984px;top:450px;width:840px"><img class=shot src=set_keys.png style="width:840px"><div class=lab style="margin-top:26px;font-size:34px">Click a button, press a key, done</div></div>''')

render(C)
