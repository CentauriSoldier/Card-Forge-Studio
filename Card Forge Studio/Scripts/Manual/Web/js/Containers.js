'use strict';
/** Manual-only container and image syntax. No source expression is evaluated. */
window.CFSManualContainers = (() => {
    function attributes(text, parent) {
        const values = {};
        while (text.trim()) {
            const match = /^\s+([a-z]+)="([^"]*)"/.exec(text);
            if (!match || !['width', 'height', 'x', 'y', 'align', 'contentalign', 'background', 'style', 'glossary', 'padding', 'shape', 'radius'].includes(match[1])) throw new Error('Invalid Container attribute. Use width, height, x, y, align, contentalign, background, style, glossary, padding, shape, or radius.');
            const [, key, value] = match;
            if (Object.hasOwn(values, key)) throw new Error('Duplicate Container attribute: ' + key);
            if (key === 'background') {
                if (!/^#[0-9a-f]{6}([0-9a-f]{2})?$/i.test(value)) throw new Error('Container backgrounds require #RRGGBB or #RRGGBBAA.');
                values[key] = value.toLowerCase();
            } else if (key === 'style' || key === 'glossary') {
                if (!/^[A-Za-z_][A-Za-z0-9_-]*$/.test(value)) throw new Error('Container style must be a named text style.');
                values[key] = value;
            } else if (key === 'shape') {
                if (!['rectangle', 'rounded', 'circle'].includes(value)) throw new Error('Container shape must be rectangle, rounded, or circle.');
                values[key] = value;
            } else if (key === 'padding' || key === 'radius') {
                if (!/^\d+\.?\d*$/.test(value) || !Number.isFinite(Number(value))) throw new Error('Container padding and radius must be nonnegative pixels.');
                values[key] = String(Number(value));
            } else if (key === 'align' || key === 'contentalign') {
                if (!['left', 'center', 'right'].includes(value)) throw new Error('Container alignment must be left, center, or right.');
                values[key] = value;
            } else {
                if (!/^\d+\.?\d*%?$/.test(value) || !Number.isFinite(parseFloat(value)) || (!['x', 'y'].includes(key) && parseFloat(value) <= 0)) throw new Error('Invalid Container dimension: ' + key);
                values[key] = String(parseFloat(value)) + (value.endsWith('%') ? '%' : '');
            }
            text = text.slice(match[0].length);
        }
        if ((values.x !== undefined || values.y !== undefined) && (!parent?.width || !parent?.height)) throw new Error('Positioned containers require a parent with explicit width and height.');
        if (values.height?.endsWith('%') && !parent?.height) throw new Error('Percentage height requires a parent with explicit height.');
        if (values.radius !== undefined && values.shape !== 'rounded') throw new Error('Use radius with shape="rounded".');
        if (values.shape === 'circle' && (!values.width || !values.height || values.width.endsWith('%') || values.height.endsWith('%') || Number(values.width) !== Number(values.height))) throw new Error('Circle containers require equal width and height in pixels.');
        return values;
    }
    function parse(source) {
        const root = {children: []}, stack = [root];
        let fence;
        const append = line => {
            const children = stack.at(-1).children;
            if (typeof children.at(-1) !== 'string') children.push('');
            children[children.length - 1] += line + '\n';
        };
        for (const line of source.replace(/\r\n?/g, '\n').split('\n')) {
            const run = /^ {0,3}(`{3,}|~{3,})/.exec(line)?.[1];
            if (fence) {
                append(line);
                if (run && run[0] === fence[0] && run.length >= fence.length && /^\s*[`~]+\s*$/.test(line)) fence = undefined;
            } else if (run) { fence = run; append(line); }
            else {
                const open = /^ {0,3}<Container(.*?)>\s*$/.exec(line);
                if (open) {
                    if (stack.length >= 33) throw new Error('Containers exceed the nesting limit of 32.');
                    const node = {attributes: attributes(open[1], stack.at(-1).attributes), children: []};
                    stack.at(-1).children.push(node); stack.push(node);
                } else if (/^ {0,3}<\/Container>\s*$/.test(line)) {
                    if (stack.length === 1) throw new Error('Container end has no start.');
                    stack.pop();
                } else append(line);
            }
        }
        if (stack.length !== 1) throw new Error('Container is missing </Container>.');
        return root;
    }
    function open(values) {
        const css = ['position:relative', 'display:flow-root', 'box-sizing:border-box', 'overflow:hidden'];
        let data = values.contentalign ? ` data-content-align="${values.contentalign}"` : '';
        for (const key of ['width', 'height', 'x', 'y', 'align']) {
            const value = values[key];
            if (value === undefined) continue;
            data += ` data-container-${key}="${value}"`;
            if (key !== 'align') css.push(({x: 'left', y: 'top'}[key] || key) + ':' + value + (value.endsWith('%') ? '' : 'px'));
        }
        if (values.x !== undefined || values.y !== undefined) {
            css.push('position:absolute');
            for (const [key, name] of [['x', 'left'], ['y', 'top']]) css.push(name + ':' + (values[key] === undefined ? '0' : values[key] + (values[key].endsWith('%') ? '' : 'px')));
        }
        for (const key of ['background', 'padding']) {
            if (values[key] === undefined) continue;
            data += ` data-container-${key}="${values[key]}"`;
            css.push(key + ':' + values[key] + (key === 'padding' ? 'px' : ''));
        }
        if (values.style) data += ` data-container-style="${values.style}"`;
        if (values.glossary) data += ` data-container-glossary="${values.glossary}"`;
        if (values.shape) data += ` data-container-shape="${values.shape}"`;
        if (values.radius !== undefined) data += ` data-container-radius="${values.radius}"`;
        if (values.shape === 'rounded') css.push('border-radius:' + (values.radius ?? '16') + 'px');
        if (values.shape === 'circle') css.push('border-radius:50%');
        if (!values.width) css.push('width:100%');
        if (values.align === 'center') css.push('margin-left:auto;margin-right:auto');
        else if (values.align === 'right') css.push('margin-left:auto;margin-right:0');
        return '<div class="manual-container"' + data + ' style="' + css.join(';') + '">';
    }
    function render(source, renderMarkdown) {
        const walk = (node, inheritedStyle, inheritedGlossary) => {
            const style = node.attributes?.style || inheritedStyle;
            const glossary = node.attributes?.glossary || inheritedGlossary;
            return node.children.map(child => typeof child === 'string' ? renderMarkdown(child, !!node.attributes, style, glossary) : open(child.attributes) + walk(child, style, glossary) + '</div>').join('\n');
        };
        return walk(parse(source));
    }
    function reference(value, catalog) {
        value = value.trim().replace(/^<(.*)>$/, '$1');
        const game = /^PATH_GAME\s*\(\s*\)\s*\+\s*"([^"\r\n]+)"$/.exec(value);
        const set = /^PATH_CARDSET\s*\(\s*"([^"\r\n]+)"\s*\)\s*\+\s*"([^"\r\n]+)"$/.exec(value);
        if (!game && !set) throw new Error('Invalid image path shorthand. See Image paths in the Markdown reference.');
        const relative = (game ? game[1] : set[2]).replace(/^\//, '');
        if (!relative || /[\x00-\x1f\\:?#%]/.test(relative) || relative.startsWith('/') || relative.split('/').some(part => !part || part === '.' || part === '..')) throw new Error('Invalid relative image path.');
        const root = game ? catalog?.game : (catalog?.sets && Object.hasOwn(catalog.sets, set[1]) ? catalog.sets[set[1]] : undefined);
        if (root === false) throw new Error('More than one card set is named ' + set[1] + '.');
        if (!root) throw new Error(game ? 'The manual game path is unavailable.' : 'Unknown card set: ' + set[1]);
        return 'referenced-images/' + root.key + '/' + relative.split('/').map(encodeURIComponent).join('/');
    }
    function installImages(md, getCatalog) {
        md.inline.ruler.before('image', 'manual_image_path', (state, silent) => {
            const rest = state.src.slice(state.pos);
            const match = /^!\[([^\]\n]*)\]\((<?PATH_(?:GAME\s*\(\s*\)|CARDSET\s*\(\s*"[^"\r\n]+"\s*\))\s*\+\s*"[^"\r\n]+">?)\)/.exec(rest);
            if (!match) return false;
            const src = reference(match[2], getCatalog());
            if (!silent) {
                const token = state.push('image', 'img', 0);
                token.attrs = [['src', src], ['alt', match[1]]]; token.content = match[1];
                token.children = []; state.md.inline.parse(match[1], state.md, state.env, token.children);
            }
            state.pos += match[0].length;
            return true;
        });
    }
    function imageURL(value, catalog) {
        if (!value.startsWith('referenced-images/')) return null;
        const [key, ...parts] = value.slice('referenced-images/'.length).split('/');
        const roots = [catalog?.game, ...Object.values(catalog?.sets || {})];
        const root = roots.find(item => item && item.key === key);
        if (!root || !parts.length) throw new Error('Referenced image root is unavailable.');
        const decoded = parts.map(decodeURIComponent);
        if (decoded.some(part => !part || part === '.' || part === '..' || /[\x00-\x1f\\/:]/.test(part))) throw new Error('Invalid referenced image path.');
        const path = root.path.replace(/\\/g, '/').replace(/\/$/, '') + '/' + decoded.join('/');
        return (path.startsWith('//') ? 'file:' : 'file:///') + path.split('/').map((part, index) => index === 0 && /^[A-Za-z]:$/.test(part) ? part : encodeURIComponent(part)).join('/');
    }
    return {parse, open, render, reference, installImages, imageURL};
})();
