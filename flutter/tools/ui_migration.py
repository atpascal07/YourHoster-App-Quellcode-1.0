#!/usr/bin/env python3
"""UI-Umbau: Material-Widgets -> adaptive_platform_ui (nur visuelle Schicht)."""
import re, sys, pathlib

DRY = '--apply' not in sys.argv

DROP_APPBAR = {
    'backgroundColor','foregroundColor','elevation','scrolledUnderElevation',
    'centerTitle','automaticallyImplyLeading','systemOverlayStyle','shape','bottom',
    'leadingWidth','toolbarHeight','titleSpacing','iconTheme','actionsIconTheme',
    'toolbarTextStyle','titleTextStyle','clipBehavior','forceMaterialTransparency',
    'primary','excludeHeaderSemantics','surfaceTintColor','shadowColor',
    'backwardCompatibility','toolbarOpacity','bottomOpacity','titleSpacing',
}
KEEP_APPBAR = {'title','titleWidget','leading','actions'}
DROP_BTN_EXTRA = {'autofocus','clipBehavior','focusNode','onLongPress','onHover','statesController','isExtended','iconAlignment'}

def skip_string(text, i):
    """i points at a quote; returns index after closing quote."""
    q = text[i]; i += 1
    n = len(text)
    while i < n:
        c = text[i]
        if c == '\\': i += 2; continue
        if c == q: return i + 1
        if c == '$' and i+1 < n and text[i+1] == '{':
            i += 2; depth = 1
            while i < n and depth:
                cc = text[i]
                if cc in '({[':
                    depth += 1; i += 1
                elif cc in ')}]':
                    depth -= 1; i += 1
                elif cc in '\'"':
                    i = skip_string(text, i)
                else:
                    i += 1
            continue  # i zeigt auf das schließende Quote des äußeren Strings
        i += 1
    return i

def match_close(text, i):
    """i = Index von '('; liefert Index nach schließender ')'."""
    assert text[i] == '(', text[i-20:i+5]
    depth = 0; n = len(text)
    while i < n:
        c = text[i]
        if c == '/' and i+1 < n and text[i+1] == '/':
            while i < n and text[i] != '\n': i += 1
            continue
        if c == '/' and i+1 < n and text[i+1] == '*':
            j = text.find('*/', i+2)
            i = n if j < 0 else j+2
            continue
        if c in '\'"':
            i = skip_string(text, i); continue
        if c in '([{': depth += 1
        elif c in ')]}':
            depth -= 1
            if depth == 0: return i + 1
        i += 1
    ctx = text[max(0,i-120):i+40]
    raise ValueError('unbalanced near: ' + repr(ctx))

def split_top(content):
    """Top-Level-Params (name: value) splitten."""
    parts = []; depth = 0; cur = ''; i = 0; n = len(content)
    while i < n:
        c = content[i]
        if c in '\'"':
            j = skip_string(content, i); cur += content[i:j]; i = j; continue
        if c in '([{': depth += 1
        elif c in ')]}': depth -= 1
        if c == ',' and depth == 0:
            parts.append(cur); cur = ''
        else:
            cur += c
        i += 1
    if cur.strip(): parts.append(cur)
    return parts

def parse_params(content):
    """-> list of (name, value_str) ; Werte können ':' enthalten."""
    out = []
    for p in split_top(content):
        p = p.strip()
        if not p: continue
        m = re.match(r'^([A-Za-z_][A-Za-z0-9_]*)\s*:\s*', p)
        if m:
            out.append((m.group(1), p[m.end():].strip()))
        else:
            out.append((None, p))  # positional / spread
    return out

# ---------- SF-Symbole für AppBar-Actions ----------
SF = {
    'Icons.add': "'plus'",
    'Icons.add_circle_outline': "'plus.circle'",
    'Icons.add_circle': "'plus.circle.fill'",
    'Icons.refresh': "'arrow.clockwise'",
    'Icons.search': "'magnifyingglass'",
    'Icons.settings': "'gearshape'",
    'Icons.more_vert': "'ellipsis'",
    'Icons.more_horiz': "'ellipsis'",
    'Icons.close': "'xmark'",
    'Icons.check': "'checkmark'",
    'Icons.delete': "'trash'",
    'Icons.edit': "'pencil'",
    'Icons.edit_outlined': "'pencil'",
    'Icons.share': "'square.and.arrow.up'",
    'Icons.copy': "'doc.on.doc'",
    'Icons.info': "'info.circle'",
    'Icons.notifications_outlined': "'bell'",
    'Icons.notifications': "'bell.fill'",
    'Icons.person_add_outlined': "'person.badge.plus'",
    'Icons.person_add': "'person.badge.plus'",
    'Icons.download': "'arrow.down.circle'",
    'Icons.upload': "'arrow.up.circle'",
    'Icons.open_in_new': "'arrow.up.forward.app'",
    'Icons.logout': "'rectangle.portrait.and.arrow.right'",
    'Icons.login': "'rectangle.portrait.and.arrow.right'",
    'Icons.play_arrow': "'play.fill'",
    'Icons.stop': "'stop.fill'",
    'Icons.pause': "'pause.fill'",
    'Icons.visibility': "'eye'",
    'Icons.visibility_off': "'eye.slash'",
    'Icons.content_copy': "'doc.on.doc'",
    'Icons.qr_code_2': "'qrcode'",
    'Icons.language': "'globe'",
    'Icons.mail_outline': "'envelope'",
    'Icons.mail': "'envelope.fill'",
    'Icons.key': "'key'",
    'Icons.bolt': "'bolt.fill'",
    'Icons.star_outline': "'star'",
    'Icons.filter_list': "'line.3.horizontal.decrease'",
    'Icons.select_all': "'checkmark.square'",
    'Icons.block': "'nosign'",
    'Icons.power_settings_new': "'power'",
    'Icons.restart_alt': "'arrow.counterclockwise'",
}
def sf_for(icon):
    return SF.get(icon, "'ellipsis.circle'")

def transform_iconbutton(content):
    params = parse_params(content)
    d = dict(params)
    onPressed = d.get('onPressed', '() {}')
    icon_v = d.get('icon', '')
    m = re.match(r'^(?:const\s+)?Icon\(\s*([^,\)]+?)\s*(?:,.*)?\)$', icon_v, re.S)
    icon_expr = m.group(1).strip() if m else 'Icons.more_horiz'
    tooltip = d.get('tooltip')
    label = f", label: {tooltip}" if tooltip else ''
    return (f'AdaptiveAppBarAction(\n'
            f'                iosSymbol: {sf_for(icon_expr)},\n'
            f'                icon: {icon_expr},\n'
            f'                onPressed: {onPressed}{label},\n'
            f'              )')

def transform_actions(block):
    """actions: [ ... ] -> IconButton zu AdaptiveAppBarAction."""
    inner_start = block.index('[') + 1
    inner_end = block.rindex(']')
    inner = block[inner_start:inner_end]
    entries = split_top(inner)
    new_entries = []
    for e in entries:
        st = e.strip()
        if not st: continue
        m = re.match(r'^(?:const\s+)?IconButton\s*\(', st)
        if m:
            op = st.index('(', st.index('IconButton'))
            close = match_close(st, op)
            args = st[op+1:close-1]
            tail = st[close:]  # Rest nach IconButton(...) – sollte leer sein
            new_entries.append('              ' + transform_iconbutton(args) + tail)
        else:
            new_entries.append('              ' + st)
    return 'actions: [\n' + ',\n'.join(new_entries) + ',\n            ]'

def transform_appbar(open_idx, text):
    close = match_close(text, open_idx + len('AppBar'))
    inner = text[open_idx+1:close-1]
    params = parse_params(inner)
    kept = []
    for name, val in params:
        if name is None:
            continue  # spread/positional verwerfen + melden
        if name in DROP_APPBAR:
            continue
        if name == 'title':
            m = re.match(r'^(?:const\s+)?Text\(\s*(\'(?:\\.|[^\'])*\'|"(?:\\.|[^"])*")\s*\)$', val)
            if m:
                kept.append(f'title: {m.group(1)}')
            elif re.match(r'^(?:const\s+)?Text\(', val):
                kept.append(f'titleWidget: {val}')
            else:
                kept.append(f'title: {val}')  # schon String
            continue
        if name == 'actions':
            kept.append(transform_actions(f'actions: {val}'))
            continue
        if name in KEEP_APPBAR:
            kept.append(f'{name}: {val}')
            continue
        print(f'  [appbar-unbekannt] {name} -> verworfen')
    body = ',\n            '.join(kept)
    return 'AdaptiveAppBar(\n            ' + body + ',\n          )', text[:open_idx] + 'AdaptiveAppBar(' + text[open_idx+len('AppBar'):close] + text[close:]

def transform_button(m, text):
    """Gefundener Button-Aufruf umschreiben."""
    start = m.start()
    open_paren = m.end() - 1
    close = match_close(text, open_paren)
    inner = text[open_paren+1:close-1]
    variant = m.group(0)[:-1]  # inkl. .tonal etc.
    base = m.group(1); suffix = m.group(2) or ''
    style_map = {
        '': None, '.tonal': 'tinted', '.tonalIcon': 'tinted',
        '.icon': None, '.filled': None, '.outlined': 'bordered',
    }
    forced_style = style_map.get(suffix)
    params = parse_params(inner)
    d = {k: v for k, v in params if k}
    onPressed = d.get('onPressed', '() {}')
    out = []
    style_expr = None
    # styleFrom extrahieren
    if 'style' in d:
        sv = d['style']
        sm = re.search(r'(\w+)\.styleFrom\s*\(', sv)
        if sm:
            sp = sv[sm.end()-1:]
            sp_close = match_close(sv, sm.end()-1)
            sargs = parse_params(sv[sm.end():sp_close-1])
            sd = dict(sargs)
            if 'backgroundColor' in sd: out.append(f'color: {sd["backgroundColor"]}')
            if 'foregroundColor' in sd: out.append(f'textColor: {sd["foregroundColor"]}')
            if 'minimumSize' in sd: out.append(f'minSize: {sd["minimumSize"]}')
            if 'padding' in sd and 'EdgeInsets' in sd['padding']: out.append(f'padding: {sd["padding"]}')
            sh = sd.get('shape', '')
            rb = re.search(r'borderRadius:\s*(BorderRadius\.[^(]*\([^)]*\)|BorderRadius\.circular\(\s*[\d.]+\s*\))', sh)
            if rb: out.append(f'borderRadius: {rb.group(1)}')
        else:
            print(f'  [button-style] nicht-styleFrom verworfen: {sv[:60]}')
    if forced_style:
        out.insert(0, f'style: AdaptiveButtonStyle.{forced_style}')
    # child / icon+label
    child = d.get('child')
    icon = d.get('icon'); label = d.get('label')
    plain_text = None
    if child:
        cm = re.match(r'^(?:const\s+)?Text\(\s*(\'(?:\\.|[^\'])*\'|"(?:\\.|[^"])*")\s*\)$', child)
        if cm: plain_text = cm.group(1)
    if plain_text is not None and icon is None:
        ctor = 'AdaptiveButton'
        out_final_args = [f'onPressed: {onPressed}', f'label: {plain_text}'] + out
    elif icon is not None and label is not None:
        lm = re.match(r'^(?:const\s+)?Text\(\s*(\'(?:\\.|[^\'])*\'|"(?:\\.|[^"])*")\s*\)$', label)
        lbl = lm.group(1) if lm else None
        im = re.match(r'^(?:const\s+)?Icon\(\s*([^,\)]+)', icon)
        ic = im.group(1).strip() if im else 'Icons.add'
        row = (f'Row(mainAxisSize: MainAxisSize.min, children: ['
               f'Icon({ic}, size: 18), const SizedBox(width: 6), {label}])')
        ctor = 'AdaptiveButton.child'
        out_final_args = [f'onPressed: {onPressed}', f'child: {row}'] + out
    elif child is not None:
        ctor = 'AdaptiveButton.child'
        out_final_args = [f'onPressed: {onPressed}', f'child: {child}'] + out
    elif icon is not None:
        ctor = 'AdaptiveButton.icon'
        out_final_args = [f'onPressed: {onPressed}', f'icon: {icon}'] + out
    else:
        ctor = 'AdaptiveButton'
        out_final_args = [f'onPressed: {onPressed}', "label: ''"] + out
    # verbleibende Extras (enabled etc.)
    for k in ('enabled',):
        if k in d: out_final_args.append(f'{k}: {d[k]}')
    for k in d:
        if k not in ('onPressed','child','icon','label','style') and k not in DROP_BTN_EXTRA and k != 'enabled':
            print(f'  [button-extra] {k} verworfen')
    return start, close, f"{ctor}(\n              " + ',\n              '.join(out_final_args) + ',\n            )'

def transform_list_padding(text):
    """ListView-Blöcke: padding -> glassListPadding (iOS26-Insets)."""
    out = []
    i = 0
    count = 0
    while True:
        m = re.search(r'\bListView(\.builder|\.separated)?\s*\(', text[i:])
        if not m: break
        start = i + m.start()
        open_paren = i + m.end() - 1
        try:
            close = match_close(text, open_paren)
        except ValueError:
            break
        block = text[open_paren+1:close-1]
        new_block = block
        pm = re.search(r'\bpadding\s*:\s*', block)
        if pm:
            val_start = pm.end()
            # Ende des padding-Werts: bis top-level ',' oder Ende
            depth = 0; j = val_start; n = len(block)
            while j < n:
                c = block[j]
                if c in '\'"':
                    j = skip_string(block, j); continue
                if c in '([{': depth += 1
                elif c in ')]}':
                    if depth == 0: break
                    depth -= 1
                elif c == ',' and depth == 0: break
                j += 1
            val = block[val_start:j].strip()
            conv = None
            e = re.match(r'^(?:const\s+)?EdgeInsets\.fromLTRB\(\s*([^,]+),\s*([^,]+),\s*([^,]+),\s*([^)]+)\)$', val, re.S)
            if e:
                l, t, r, b = [x.strip() for x in e.groups()]
                args = f'top: {t}, bottom: {b}'
                if l != '16': args = f'left: {l}, ' + args
                if r != '16': args = args + f', right: {r}'
                conv = f'glassListPadding(context, {args})'
            else:
                e2 = re.match(r'^(?:const\s+)?EdgeInsets\.only\((.*)\)$', val, re.S)
                if e2:
                    od = dict(parse_params(e2.group(1)))
                    if 'top' in od or 'bottom' in od:
                        args = f'top: {od.get("top","0")}, bottom: {od.get("bottom","0")}'
                        if od.get('left','0') != '0': args = f'left: {od["left"]}, ' + args
                        if od.get('right','0') != '0': args = args + f', right: {od["right"]}'
                        conv = f'glassListPadding(context, {args})'
                else:
                    e3 = re.match(r'^(?:const\s+)?EdgeInsets\.symmetric\((.*)\)$', val, re.S)
                    if e3:
                        sd = dict(parse_params(e3.group(1)))
                        h = sd.get('horizontal', '0'); v = sd.get('vertical', '0')
                        conv = f'glassListPadding(context, left: {h}, top: {v}, right: {h}, bottom: {v})'
                    else:
                        e4 = re.match(r'^(?:const\s+)?EdgeInsets\.all\(\s*([^)]+)\)$', val)
                        if e4:
                            a = e4.group(1).strip()
                            conv = f'glassListPadding(context, left: {a}, top: {a}, right: {a}, bottom: {a})'
            if conv:
                new_block = block[:pm.end()] + conv + block[j:]
                count += 1
            else:
                print(f'  [list-padding] unverändert: {val[:60]!r}')
        else:
            print('  [list-padding] KEIN padding-Param – übersprungen')
        out.append(text[i:open_paren+1]); out.append(new_block)
        i = close - 1  # schließende Klammer für den nächsten Abschnitt aufbewahren
    out.append(text[i:])
    return ''.join(out), count

def process(path):
    text = path.read_text()
    orig = text
    # 1) Buttons (mehrfach, von hinten nach vorn, um Indizes zu schonen)
    pat = re.compile(r'\b(FilledButton|ElevatedButton|OutlinedButton|TextButton)(\.tonalIcon|\.tonal|\.icon|\.filled|\.outlined)?\s*\(')
    while True:
        m = pat.search(text)
        if not m: break
        # Debug-Kontext bei Fehlern:
        try:
            pass
        except Exception:
            raise
        # AdaptiveButton-Ergebnisse nicht erneut treffen: Muster matcht nur
        # Material-Namen, OK. Aber Einfügen erzeugt 'AdaptiveButton(' – passt nicht.
        try:
            start, close, repl = transform_button(m, text)
        except ValueError as e:
            print(f'  [FEHLER button] {m.group(0)!r} in {path}: {e}')
            # Diesen Treffer überspringen: von hinten suchen
            rest = text[m.end():]
            m2 = pat.search(rest)
            if not m2: break
            # markieren durch Überschreiben mit Platzhalter? -> abbruch
            raise SystemExit(f'Abbruch {path}: {e}')
        text = text[:start] + repl + text[close:]
    # 2) AppBar -> AdaptiveAppBar
    # AppBar sauber (iterativ mit korrektem Präfix):
    while True:
        m = re.search(r'\bappBar\s*:\s*AppBar\s*\(', text)
        if not m: break
        open_idx = m.end() - 1
        close = match_close(text, open_idx)
        inner = text[open_idx+1:close-1]
        params = parse_params(inner)
        kept = []
        for name, val in params:
            if name is None:
                print('  [appbar] positional verworfen'); continue
            if name in DROP_APPBAR: continue
            if name == 'title':
                mm = re.match(r'^(?:const\s+)?Text\(\s*(\'(?:\\.|[^\'])*\'|"(?:\\.|[^"])*")\s*\)$', val)
                if mm:
                    kept.append(f'title: {mm.group(1)}')
                elif re.match(r'^(?:const\s+)?Text\(', val):
                    kept.append(f'titleWidget: {val}')
                else:
                    kept.append(f'title: {val}')
                continue
            if name == 'actions':
                kept.append(transform_actions(f'actions: {val}'))
                continue
            if name in KEEP_APPBAR:
                kept.append(f'{name}: {val}')
                continue
            print(f'  [appbar] {name} verworfen')
        body = ',\n            '.join(kept)
        inner_repl = ('\n            ' + body + ',\n          ') if body else ''
        text = text[:m.start()] + 'appBar: AdaptiveAppBar(' + inner_repl + ')' + text[close:]
    # 3) Scaffold -> AdaptiveScaffold
    text, n_scaf = re.subn(r'(?<![A-Za-z0-9_])Scaffold\(', 'AdaptiveScaffold(', text)
    # 4) ListView-Paddings
    text, n_pad = transform_list_padding(text)
    if text != orig:
        path.write_text(text)
    return n_scaf, n_pad

total_s = total_p = 0
for f in sorted(pathlib.Path('lib').rglob('*.dart')):
    t = f.read_text()
    if not re.search(r'(?<![A-Za-z0-9_])Scaffold\(|\bappBar\s*:\s*AppBar\s*\(|\b(FilledButton|ElevatedButton|OutlinedButton|TextButton)(\.\w+)?\s*\(|\bListView(\.\w+)?\s*\(', t):
        continue
    print(f'--- {f}')
    s, p = process(f)
    total_s += s; total_p += p
print(f'\n{"DRY-RUN" if DRY else "APPLY"}: {total_s} Scaffolds, {total_p} ListView-Paddings')
