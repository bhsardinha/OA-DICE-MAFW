#!/usr/bin/env python3
"""tools/nibwires.py FILE.nib...   Print a compiled nib's outlets, actions and bindings, and its views with frames and MX keys. Reads only."""
import plistlib, sys
for name in sys.argv[1:]:
    o = plistlib.load(open(name, 'rb'))['$objects']
    g = lambda x: o[x.data] if isinstance(x, plistlib.UID) else x
    cls = lambda x: g(x['$class'])['$classname']
    def nm(u):
        x = g(u)
        if isinstance(x, dict) and '$class' in x:
            c = str(g(x['NSClassName'])) + '*' if 'NSClassName' in x else cls(x)
            f = x.get('NSFrame') or x.get('NSFrameSize'); return c + (' ' + str(g(f)) if f is not None else '')
        return str(x)
    print('===', name.split('/')[-1]); out = []
    for x in o:
        if not (isinstance(x, dict) and '$class' in x): continue
        c = cls(x)
        if 'Connector' in c:
            opt = g(x.get('NSOptions')); opt = {str(g(k)): str(g(v)) for k, v in zip(opt['NS.keys'], opt['NS.objects'])} if isinstance(opt, dict) and 'NS.keys' in opt else ''
            out.append('%-10s %s -> %s | %s %s' % (c.replace('NSNib', '')[:10], nm(x.get('NSSource')), nm(x.get('NSDestination')), g(x.get('NSLabel')), opt))
        elif 'NSFrame' in x or 'NSFrameSize' in x:
            out.append('view       %s | %s' % (nm(plistlib.UID(o.index(x))), {k: nm(v) if isinstance(v, plistlib.UID) else v for k, v in x.items() if k.startswith('MX')}))
    print('\n'.join(sorted(out)))
