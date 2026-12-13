#!/usr/bin/env python3
"""Verifies shared/content/questions.json: unique ids, valid units, answers re-derived with sympy, options unique."""
import json, sys, os, collections
sys.path.insert(0, os.path.join(os.path.dirname(__file__), 'content_src'))
import build_questions as bq
root = os.path.join(os.path.dirname(__file__), '..', 'shared', 'content')
qs = json.load(open(os.path.join(root, 'questions.json')))
units = {u['id'] for s in json.load(open(os.path.join(root, 'syllabus.json')))['subjects'] for u in s['units']} \
    if isinstance(json.load(open(os.path.join(root, 'syllabus.json'))), dict) and 'subjects' in json.load(open(os.path.join(root, 'syllabus.json'))) else None
errs = []
ids = [q['id'] for q in qs]
if len(ids) != len(set(ids)): errs.append('duplicate ids')
fresh = {q['id']: q for q in bq.build()}
if set(fresh) != set(ids): errs.append('questions.json is stale; rerun build_questions.py')
for q in qs:
    if units is not None and q['unit'] not in units: errs.append(f"{q['id']}: unknown unit")
    if not q['steps']: errs.append(f"{q['id']}: no steps")
    if q['kind'] == 'mcq':
        c = q['options']['choices']
        if len(c) != 4 or len(set(c)) != 4: errs.append(f"{q['id']}: options not 4 unique {c}")
        if not 0 <= q['options']['correct'] < 4: errs.append(f"{q['id']}: bad correct index")
    elif q['kind'] == 'num':
        if 'answer' not in q: errs.append(f"{q['id']}: no answer")
    f = fresh.get(q['id'])
    if f and (f.get('answer') != q.get('answer') or f.get('options') != q.get('options')): errs.append(f"{q['id']}: answer differs on re-evaluation")
counts = collections.Counter(q['unit'] for q in qs)
print(f"{len(qs)} questions, {len(counts)} units, min/unit {min(counts.values())}, kinds {dict(collections.Counter(q['kind'] for q in qs))}, manual-checked {sum(1 for q in qs if q.get('manual'))}")
for e in errs: print('ERROR', e)
sys.exit(1 if errs else 0)
