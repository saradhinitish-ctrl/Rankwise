"""Builds shared/content/questions.json from the DSL sources. Numeric answers are evaluated with sympy."""
import json, hashlib, sys, os, random
import sympy as sp
sys.path.insert(0, os.path.dirname(__file__))
import questions_physics_maths as pm
import questions_chemistry as ch  # shares pm.Q registry
import questions_batch2_physics, questions_batch2_chem, questions_batch2_math  # noqa: F401
x, g = sp.symbols('x g')
NS = {k: getattr(sp, k) for k in ['sqrt','sin','cos','tan','pi','log','exp','integrate','Rational','factorial','binomial','atan','asin','acos']}
NS.update(x=x, g=10, e=sp.E, abs=abs, Abs=sp.Abs, round=round, min=min, max=max, atan2=sp.atan2)

def ev(expr, v=None):
    ns = dict(NS)
    if v is not None: ns['v'] = v
    r = sp.sympify(eval(expr, {"__builtins__": {}}, ns))
    return float(sp.N(r))

def fmt(val):
    s = f"{val:.3g}"
    if 'e' in s: s = f"{val:.3e}"
    return s

def build():
    out, per_unit = [], {}
    for item in pm.Q:
        n = per_unit.get(item['unit'], 0) + 1
        per_unit[item['unit']] = n
        qid = f"{item['unit']}-{n:02d}"
        rec = dict(id=qid, unit=item['unit'], kind=item['kind'], difficulty=item['d'], stem=item['stem'],
                   steps=item['steps'], source='original')
        if item['expr'] != "":
            v = ev(item['expr'])
            if item['kind'] == 'num':
                rec['answer'] = float(f"{v:.6g}"); rec['unit_label'] = item['ul']
            else:
                correct = fmt(v)
                wrong = [fmt(ev(d, v)) for d in (item['distract'] or [])]
                rec.update(options=_shuffle(qid, correct, wrong), unit_label=item['ul'])
        else:
            rec.update(options=_shuffle(qid, item['correct'], item['wrong']), manual=True)
        out.append(rec)
    return out

def _shuffle(qid, correct, wrong):
    opts = [correct] + list(wrong)
    random.Random(int(hashlib.sha256(qid.encode()).hexdigest()[:8], 16)).shuffle(opts)
    return dict(choices=opts, correct=opts.index(correct))

if __name__ == '__main__':
    qs = build()
    dest = os.path.join(os.path.dirname(__file__), '../../shared/content/questions.json')
    json.dump(qs, open(dest, 'w'), ensure_ascii=False, indent=1)
    print(len(qs), 'questions written')
