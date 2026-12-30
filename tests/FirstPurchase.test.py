#!/usr/bin/env python3
"""Run the actual affordable first-purchase suggestion; it never buys anything."""
from pathlib import Path
import subprocess,tempfile
ROOT=Path(__file__).resolve().parents[1]
s=(ROOT/'src/client/HomeController.luau').read_text();a=s.index('\tlocal function firstProduct(');b=s.index('\n\tlocal function t(',a)
body='local Finishes = require("../src/shared/FurnitureFinishes")\n'+s[a:b]
checks='''
local products={{id="bookcase-v1",dollars=280},{id="cheap",dollars=120},{id="floor-plant-v1",dollars=180},{id="floor-plant-coral-v1",dollars=180}}
assert(firstProduct({catalog=products,dollars=250})=="floor-plant-v1","Affordable first plant not focused")
assert(firstProduct({catalog=products,dollars=150})=="cheap","Cheaper affordable fallback missing")
assert(firstProduct({catalog=products,dollars=100})==nil,"Unaffordable product recommended")
assert(firstProduct({catalog={{id="b",dollars=99},{id="a",dollars=99}},dollars=100})=="a","Tie not deterministic")
assert(firstProduct({catalog={products[4]},dollars=250})==nil,"Suggestion focuses a hidden variation ID")
assert(products[1].id=="bookcase-v1" and products[3].dollars==180,"Suggestion changed catalog")
local early=shopCatalog({catalog=products,dollars=0,onboarding="SUBMIT"})
local confirmed=shopCatalog({catalog=products,dollars=250,onboarding="BUY"})
assert(early==products and confirmed[1].id=="floor-plant-v1" and confirmed[2]==products[1] and confirmed[3]==products[2],"Late reward must put the first affordable item above the normal catalog")
assert(shopCatalog({catalog=products,dollars=150,onboarding="BUY"})[1].id=="cheap","Affordable fallback was hidden")
assert(shopCatalog({catalog=products,dollars=100,onboarding="BUY"})==products,"Moved an item the player could not afford")
assert(shopCatalog({catalog=products,dollars=250,onboarding="DONE"})==products and products[1].id=="bookcase-v1","Onboarding permanently reordered the catalog")
'''
with tempfile.NamedTemporaryFile('w',suffix='.luau',dir=ROOT/'.tools')as f:
 f.write(body+checks);f.flush();subprocess.run([str(ROOT/'.tools/bin/luau'),f.name],cwd=ROOT,check=True)
print('PASS FirstPurchase: late reward, visible recommendation, affordable fallback, and unchanged catalog')
