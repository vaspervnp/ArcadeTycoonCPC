#!/usr/bin/env python3
"""A month-by-month model of twenty years of Ufadiko, for balancing.

    python3 tools/balance.py

Not the game: a spreadsheet in code. It follows the rules of src/ (inflation
index, release months, popularity fading with age, second-hand prices, the
crowd per on-screen customer, rent, wages, electricity, parts) with the
per-month numbers measured in the headless emulator (about 30 customers on
screen per month once there is anything to play, ~208 GRD of 1982 money spent
per visitor), and plays a few strategies from January 1982 to July 2002. It
prints the cash at a few points and the final fortune in euros, which is what
the ending's titles are set against (rank_tab in src/ending.asm).
"""
import re
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def table(name, src="src/items.asm", kind="db"):
    text = open(os.path.join(ROOT, src)).read()
    block = text[text.index(name + ":"):]
    block = block[block.index("\n") + 1:]
    vals = []
    for line in block.splitlines():
        line = line.split(";")[0].strip()
        if not line:
            continue
        if kind == "db" and line.startswith("db"):
            vals += [int(v) if v.strip().isdigit() else v.strip() for v in line[2:].split(",")]
        elif kind == "price" and line.startswith("PRICE"):
            vals.append(int(line.split()[1]))
        else:
            break
    return vals


INFL = [10, 12, 14, 17, 21, 24, 28, 32, 38, 46, 53, 60, 66, 72, 78, 82, 86, 89, 91, 95, 98]
AGE_ITEMS = 40          # 30 video games + 10 pinballs (src/items.asm)
PINBALLS = range(30, 40)
REL = table("item_rel")[:AGE_ITEMS]
POP = table("item_pop")[:AGE_ITEMS]
PRICE = table("item_price", kind="price")
BASKET = {8, 15}
EURO = 340.75
LAST_M = 246

SPRITES = 30            # customers on screen per month (measured)
SPEND = 208             # 1982 GRD per visitor (measured)
RENT, RENT_B, DEI, CASHIER, ELEC, GUARD, LOOKOUT = 30000, 10000, 3000, 25000, 30000, 28000, 15000
PARTS = 5000
GAMBLE_MONTH = 60000    # per froutaki / poker, 1982 money (rough, from the M4 test)
KANTINA_MONTH = 25000   # profit, 1982 money (rough)


def infl(m):
    return INFL[min(m // 12, 20)]


def pop_now(g, m):
    if 66 <= m <= 71 and g in BASKET:
        return 8
    age = m - REL[g]
    if g in PINBALLS:           # mechanical: fades at half the speed
        age //= 2
    drop = 0
    for months, d in ((12, 1), (36, 2), (60, 4), (96, 6)):
        if age >= months:
            drop = d
    return max(1, POP[g] - drop)


def price_now(g, m):
    p = PRICE[g]
    return p // 2 if m - REL[g] >= 48 else p


def play(strategy, verbose=False):
    cash = 750000.0
    games = []                      # game ids on the floor
    basement = gambling = kantina = False
    log = {}
    for m in range(0, LAST_M + 1):
        f = infl(m) / 10
        out = [g for g in range(AGE_ITEMS) if REL[g] <= m]
        strategy(m, f, out, games, locals_ := {"cash": cash})
        cash = locals_["cash"]
        basement = basement or locals_.get("basement", False)
        gambling = gambling or locals_.get("gambling", False)
        kantina = kantina or locals_.get("kantina", False)
        appeal = sum(pop_now(g, m) for g in games) // 6
        if gambling:
            appeal += (7 + 7 + 5) // 6
        crowd = 5 + 10 * min(appeal, 20)
        visitors = SPRITES * crowd if appeal else 0
        spend = SPEND * (1.5 if 180 <= m <= 191 else 1)
        income = visitors * spend * f
        if 66 <= m <= 71:
            income += sum(1 for g in games if g in BASKET) * 0.15 * income
        if gambling:
            income += 3 * GAMBLE_MONTH * f
        if kantina:
            income += KANTINA_MONTH * f
        n = len(games) + (3 if gambling else 0) + (1 if kantina else 0)
        pins = sum(1 for g in games if g in PINBALLS)       # twice the wear: twice the parts
        wages = CASHIER + (ELEC + PARTS * (1 + pins) if len(games) >= 4 else 0)
        if basement:
            wages += GUARD + LOOKOUT
        bills = (RENT + (RENT_B if basement else 0) + DEI * n + wages) * f
        if len(games) < 4:          # no electrician: repairs at 1/200 of the price per %
            bills += sum(price_now(g, m) for g in games) / 200 * 25
        cash += income - bills
        if cash < 0:
            cash = 0
        if m % 48 == 0 or m == LAST_M:
            log[1982 + m // 12] = (int(cash), len(games), appeal, crowd)
    if verbose:
        for y, v in log.items():
            print(f"    {y}: cash {v[0]:>13,} GRD  machines {v[1]:>2}  appeal {v[2]:>2}  crowd {v[3]}")
    return cash / EURO


def buy(st, games, g, m):
    p = price_now(g, m)
    if st["cash"] >= p:
        st["cash"] -= p
        games.append(g)
        return True
    return False


def lazy(m, f, out, games, st):
    """Two cabinets in 1982, nothing ever again."""
    if m == 0:
        buy(st, games, 0, m)
        buy(st, games, 1, m)


def steady(m, f, out, games, st, size=4, reserve=300000):
    """Keep `size` cabinets, swap the oldest for the newest release when
    there is money to spare."""
    if m == 0:
        buy(st, games, 1, m)
        buy(st, games, 0, m)
    newest = [g for g in out if g not in games]
    while newest and len(games) < size and st["cash"] - price_now(newest[-1], m) > reserve * f:
        buy(st, games, newest.pop(), m)
    if m % 12 == 6 and newest and len(games) >= size:
        old = min(games, key=lambda g: (pop_now(g, m), REL[g]))
        g = max(newest, key=lambda g: (pop_now(g, m), REL[g]))
        if pop_now(g, m) > pop_now(old, m) and st["cash"] - price_now(g, m) > reserve * f:
            games.remove(old)
            st["cash"] += price_now(old, m) // 2
            buy(st, games, g, m)


def big(m, f, out, games, st):
    """Grow to a full floor, basement with gambling from 1984, kantina."""
    steady(m, f, out, games, st, size=12, reserve=200000)
    if m == 24 and st["cash"] > 900000:
        st["cash"] -= 350000 + 3 * 120000 * f
        st["basement"] = st["gambling"] = True
    if m == 12 and st["cash"] > 200000:
        st["cash"] -= 120000 * f
        st["kantina"] = True


RANKS = [(2000, "small-time operator"), (100000, "King of Kamara"),
         (500000, "Tycoon of Thessaloniki"), (2000000, "Arcade Legend")]


def rank(eur):
    title = "bankrupt"
    for limit, name in RANKS:
        if eur >= limit:
            title = name
    return title


def main():
    for name, s in (("lazy: two cabinets, never more", lazy),
                    ("steady: four cabinets kept fresh", steady),
                    ("big: full floor, basement, kantina", big)):
        print(name)
        eur = play(s, verbose=True)
        print(f"    -> fortune {eur:,.0f} EUR: {rank(eur)}")


if __name__ == "__main__":
    main()
