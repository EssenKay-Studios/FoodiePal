#!/usr/bin/env python3
"""Builds assets/foods_usda.json and assets/foods_indb.json. Needs openpyxl.

usage: build_foods.py <surveyDownload.json> <sr_legacy.json> <INDB.xlsx> <ifct_regional.json> <off_india.jsonl|-> <assets dir> [foundation.json]
Every food carries 'fi', its dietary fibre in g per 100 g (omitted only when the source has no value). Pass - for the
Open Food Facts file to leave assets/foods_off.json as it is. Open Food Facts products without a fibre value are left out.
Sources: USDA FoodData Central (FNDDS 2021-2023, SR Legacy, Foundation Foods; CC0) and
Indian Nutrient Databank (github.com/lindsayjaacks/Indian-Nutrient-Databank-INDB-) and
IFCT 2017, NIN (github.com/nithyamani/IndianFoodComposition). Those two carry no redistribution licence.
Open Food Facts (ODbL), filtered to products sold in India.
"""
import json
import re
import sys

import openpyxl

MAX_PORTIONS = 6
SKIP_PORTION = re.compile(r'surface inch|guideline|^\d+ *(oz|g|gram)s?\b', re.I)
LIQUID = {'bowl', 'soup bowl', 'small bowl', 'plate', 'glass', 'tall glass', 'cup', 'tea cup'}


def num(x):
    return round(x + 0.0, 1)


def add_portion(portions, label, grams):
    label = re.sub(r'\s+', ' ', str(label or '')).strip().rstrip(',')
    if not label or not grams or grams <= 0 or SKIP_PORTION.search(label):
        return
    if label.lower() == 'quantity not specified':
        label = 'typical serving'
    label = re.sub(r'^1 +', '', label)
    if len(label) > 32:
        label = label[:label.rfind(' ', 0, 32)]
    if label not in portions and len(portions) < MAX_PORTIONS:
        portions[label] = num(grams)


def usda_food(x, name, portions):
    n = {str(a['nutrient'].get('number')): a.get('amount') for a in x['foodNutrients'] if a.get('nutrient')}
    # Foundation Foods list energy by Atwater factors (957 general, 958 specific) rather than 208.
    if n.get('208') is None:
        n['208'] = n.get('957') if n.get('957') is not None else n.get('958')
    if n.get('208') is None:
        return None
    food = {'n': name, 'k': num(n['208']), 'p': num(n.get('203') or 0), 'c': num(n.get('205') or 0), 'f': num(n.get('204') or 0), 's': portions}
    if n.get('291') is not None:
        food['fi'] = num(n['291'])
    return food


def build_usda(survey, legacy, foundation=()):
    out, seen = [], set()

    def keep(food):
        if food and food['n'].lower() not in seen:
            seen.add(food['n'].lower())
            out.append(food)

    for x in survey:
        if 'Infant formula' in x['description'] or 'baby' in x['description'].lower():
            continue
        name = re.sub(r',? *NS as to [^,]*', '', x['description']).strip()
        portions = {}
        for p in sorted(x.get('foodPortions', []), key=lambda p: p.get('portionDescription') != 'Quantity not specified'):
            add_portion(portions, p.get('portionDescription'), p.get('gramWeight'))
        keep(usda_food(x, name, portions))
    for x in legacy:
        if x['foodCategory']['description'] == 'Baby Foods':
            continue
        portions = {}
        for p in x.get('foodPortions', []):
            amount = p.get('amount') or 1
            add_portion(portions, p.get('modifier') or p.get('portionDescription'), (p.get('gramWeight') or 0) / amount)
        keep(usda_food(x, x['description'], portions))
    for x in foundation:
        if not x:
            continue
        portions = {}
        for p in x.get('foodPortions', []):
            amount = p.get('amount') or 1
            add_portion(portions, p.get('modifier') or p.get('portionDescription'), (p.get('gramWeight') or 0) / amount)
        keep(usda_food(x, x['description'], portions))
    return fill_fibre(out)


ANIMAL = re.compile(r'liver|pork|beef|bacon|lamb|veal|fish|seal,|walrus|moose|caribou|whale|chicken|turkey|egg|cheese|ham\b|sausage|salmon|shrimp|jerky|meat|oil|lard|tallow|bone|duck|goose|venison|deer|elk|bear|rabbit', re.I)


def head(name):
    return name.split(',')[0].strip().lower()


def fill_fibre(foods):
    """SR Legacy has no fibre analysis for some foods. Take it from the closest same-named food that has one
    (scaled by carbohydrate), call animal foods and anything with almost no carbohydrate fibre-free (fibre is part
    of carbohydrate). Foods with no usable match are kept without a fibre value (the app shows them as 0 g)."""
    known = {}
    for f in foods:
        if 'fi' in f and f['c'] > 0.5:
            known.setdefault(head(f['n']), []).append(f)
    kept = []
    for f in foods:
        if 'fi' not in f:
            if f['c'] <= 0.5 or ANIMAL.search(f['n']):
                f['fi'] = 0
            else:
                sibs = [g for g in known.get(head(f['n']), []) if abs(g['k'] - f['k']) <= max(0.25 * f['k'], 8) and abs(g['c'] - f['c']) <= max(0.25 * f['c'], 3)]
                if not sibs:
                    kept.append(f)
                    continue
                g = min(sibs, key=lambda g: abs(g['k'] - f['k']) + abs(g['c'] - f['c']))
                f['fi'] = num(min(g['fi'] * f['c'] / g['c'], f['c']))
        kept.append(f)
    return kept


def plausible(r):
    """INDB counts all frying oil as eaten and some rows are per dry weight, so keep only believable rows."""
    kcal, serving, unit = r['energy_kcal'], r['unit_serving_energy_kcal'], str(r['servings_unit'] or '').strip()
    if not kcal or not serving or not unit:
        return False
    grams = serving / kcal * 100
    fat_share = r['fat_g'] * 9 / kcal
    if abs(4 * r['protein_g'] + 4 * r['carb_g'] + 9 * r['fat_g'] - kcal) > 0.25 * kcal:
        return False
    if serving > 800 or not 5 <= grams <= 500:
        return False
    if unit.lower() != 'tablespoon' and (fat_share > 0.65 or r['fat_g'] > 35):
        return False
    if unit.lower() in LIQUID and (kcal > 300 or kcal < 25 and fat_share > 0.5 or grams < 60):
        return False
    if unit.lower() not in ('biscuit', 'tablespoon', 'slice', 'piece') and kcal > 330 and fat_share < 0.3:
        return False
    if unit.lower() == 'small bowl' and grams > 300 or unit.lower() in ('biscuit', 'cookie') and grams > 40:
        return False
    return True


def build_indb(path):
    rows = openpyxl.load_workbook(path, read_only=True, data_only=True).worksheets[0].iter_rows(values_only=True)
    head = next(rows)
    out, dropped = [], 0
    for row in rows:
        r = dict(zip(head, row))
        if not plausible(r):
            dropped += 1
            continue
        grams = r['unit_serving_energy_kcal'] / r['energy_kcal'] * 100
        out.append({
            'n': re.sub(r'\s+', ' ', r['food_name']).strip(),
            'k': num(r['energy_kcal']), 'p': num(r['protein_g']), 'c': num(r['carb_g']), 'f': num(r['fat_g']),
            's': {str(r['servings_unit']).strip(): num(grams)},
            **({'fi': num(r['fibre_g'])} if r.get('fibre_g') is not None else {}),
        })
    return out, dropped


def build_ifct(path):
    """IFCT 2017 ingredients, with regional names as search aliases. Grains, dals and meats are measured raw."""
    uncooked = set('ABNOPQRS')
    out = []
    for x in json.load(open(path, encoding='utf8', errors='replace')):
        values = {c['code']: c['value'] for group in x['nutrients'] for c in group['composition']}

        def value(code):
            match = re.match(r'[\d.]+', str(values.get(code) or 0))
            return float(match.group()) if match else 0.0

        kcal, protein, carbs, fat = value('enerc') / 4.184, value('protcnt'), value('choavldf'), value('fatce')
        # Oils have no energy value in the source, and a few rows don't add up: drop rather than mislead.
        if kcal <= 0 or abs(4 * protein + 4 * carbs + 9 * fat - kcal) > 0.3 * max(kcal, 20):
            continue
        name = re.sub(r'\s*\([A-Z][a-z]+ [^)]*\)\s*$', '', x['name']).strip()
        if x['code'][0] in uncooked and 'raw' not in name.lower():
            name += ' (uncooked)'
        names = x.get('regionalNames') or {}
        aliases = {v.strip() for k, v in names.items() if k not in ('Scientific Name', 'Common Name') and isinstance(v, str)}
        food = {'n': name, 'k': num(kcal), 'p': num(protein), 'c': num(carbs), 'f': num(fat), 's': {}, 'a': ' '.join(sorted(aliases))}
        # Blank fibre in IFCT means none: eggs, meat, milk, jaggery.
        food['fi'] = num(value('fibtg'))
        out.append(food)
    return out


def build_off(path):
    """Branded products sold in India, from an Open Food Facts export filtered to one JSON object a line."""
    out, seen = [], set()
    for line in open(path, encoding='utf8'):
        x = json.loads(line)
        brand = (x.get('brands') or '').split(',')[0].strip()
        name = re.sub(r'\s+', ' ', x.get('product_name') or '').strip()
        if 'india' not in [c.strip().lower() for c in (x.get('countries_en') or '').split(',')]:
            continue
        if not brand or not re.search('[A-Za-z]{3}', name) or re.search(r'[^\x00-\x7f]', name + brand) or len(name) > 70:
            continue
        try:
            kcal, protein, carbs, fat = (float(x[k]) for k in ('energy-kcal_100g', 'proteins_100g', 'carbohydrates_100g', 'fat_100g'))
            serving = float(x.get('serving_quantity') or 0)
        except (TypeError, ValueError):
            continue
        if not 0 < kcal <= 902 or min(protein, carbs, fat) < 0 or abs(4 * protein + 4 * carbs + 9 * fat - kcal) > 0.3 * max(kcal, 20):
            continue
        label = name if brand.lower() in name.lower() else f'{name} ({brand})'
        if label.lower() in seen:
            continue
        seen.add(label.lower())
        food = {'n': label, 'k': num(kcal), 'p': num(protein), 'c': num(carbs), 'f': num(fat), 's': {'serving': num(serving)} if 1 <= serving <= 1000 and serving != 100 else {}}
        try:
            fibre = float(x['fiber_100g'])
        except (KeyError, TypeError, ValueError):
            fibre = 0 if carbs <= 0.5 else None
        # Open Food Facts is crowd-sourced and Indian labels often leave fibre out: keep the product anyway and
        # leave fibre off when it is missing or impossible (more than the carbohydrate); fill_off_fibre tries next.
        if fibre is not None and 0 <= fibre <= carbs + 0.5:
            food['fi'] = num(fibre)
        out.append(food)
    return out


STOP = {'with', 'and', 'the', 'ready', 'instant', 'fresh', 'pack', 'mix', 'flavour', 'flavor', 'classic', 'original', 'special', 'plain', 'free', 'from'}


def words(name):
    return {w for w in re.findall('[a-z]{4,}', name.lower()) if w not in STOP}


def fill_off_fibre(products, reference):
    """For packaged products that don't declare fibre, borrow it from the closest lab-analysed food: same food
    word in the name and nearly the same calories, protein, carbohydrate and fat, scaled by carbohydrate."""
    refs = [(words(r['n']), r) for r in reference if 'fi' in r and r['c'] > 0.5]
    filled = 0
    for f in products:
        if 'fi' in f:
            continue
        if f['c'] <= 0.5:
            f['fi'] = 0
            continue
        mine, best, score = words(f['n']), None, None
        for w, r in refs:
            if not mine & w:
                continue
            if abs(r['k'] - f['k']) > max(0.15 * f['k'], 12) or abs(r['c'] - f['c']) > max(0.2 * f['c'], 4) \
                    or abs(r['p'] - f['p']) > max(0.25 * f['p'], 2.5) or abs(r['f'] - f['f']) > max(0.25 * f['f'], 2.5):
                continue
            d = abs(r['k'] - f['k']) / max(f['k'], 1) + abs(r['c'] - f['c']) / max(f['c'], 1) + abs(r['p'] - f['p']) / max(f['p'], 1) + abs(r['f'] - f['f']) / max(f['f'], 1) - len(mine & w)
            if score is None or d < score:
                best, score = r, d
        if best:
            f['fi'] = num(min(best['fi'] * f['c'] / best['c'], f['c']))
            filled += 1
    return filled


def main(survey, legacy, indb, ifct, off, assets, foundation=None):
    extra = json.load(open(foundation))['FoundationFoods'] if foundation else []
    usda = build_usda(json.load(open(survey))['SurveyFoods'], json.load(open(legacy))['SRLegacyFoods'], extra)
    indian, dropped = build_indb(indb)
    builds = [('foods_usda.json', usda), ('foods_indb.json', indian), ('foods_ifct.json', build_ifct(ifct))]
    if off != '-':
        products = build_off(off)
        reference = usda + indian + builds[2][1] + json.load(open(f'{assets}/foods.json'))
        print('off fibre filled from lab foods:', fill_off_fibre(products, reference))
        builds.append(('foods_off.json', products))
    for name, data in builds:
        print(name, len(data), 'with fibre', sum('fi' in f for f in data))
        json.dump(data, open(f'{assets}/{name}', 'w'), separators=(',', ':'), ensure_ascii=False)
    print(f'usda {len(usda)} indb kept {len(indian)} dropped {dropped}')


if __name__ == '__main__':
    main(*sys.argv[1:])
