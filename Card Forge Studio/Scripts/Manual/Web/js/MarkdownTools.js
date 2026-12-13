'use strict';
(() => {
    const tools = document.querySelector('.markdown-tools');
    if (!tools) return;
    const markdownHelp = tools.querySelector('span.small');
    const quicksheetHelp = document.createElement('span');
    quicksheetHelp.className = 'small';
    quicksheetHelp.textContent = 'Quicksheets';
    tools.append(quicksheetHelp);
    for (const help of [markdownHelp, quicksheetHelp].filter(Boolean)) {
        const quicksheet = help === quicksheetHelp;
        const content = document.createElement('div');
        const introduction = document.createElement('p');
        introduction.textContent = quicksheet
            ? 'Give your quicksheet a title and an order number. Put any Markdown content inside—no heading required. Marked content appears only in Quicksheets in exported Web and PDF manuals. The source file stays unchanged. The optional end marker returns subsequent text to the rulebook; without it, capture runs to the end of that file.'
            : 'Leave a blank line between paragraphs and before lists, headings, quotations, tables, or code blocks. Put a space after heading and list markers.';
        content.append(introduction);
        const examples = quicksheet ? [
            ['Start and optional end', '<!-- quicksheet: Decks; order: 2 -->\n**Empty Draw Piles**\nShuffle the discard pile to form a new draw pile.\n<!-- /quicksheet -->\nThis text stays in the rulebook.'],
            ['Add to the same sheet from another file', '<!-- quicksheet: Decks; order: 2 -->\nMore reference material for Decks, continuing to the end of this file.'],
            ['Titles and order', 'quicksheet: the visible title. Reuse the exact same title to combine blocks.\norder: a whole number, starting at 0. Lower numbers appear first.\nEqual order numbers sort alphabetically by title, ignoring capitalization.\nUse the same order number for all blocks with the same title.\nCombined content follows manual file order, then its order within each file.\nNo section ID, source number, or heading is needed.'],
            ['Multiple blocks in one file', 'Close one block with <!-- /quicksheet --> before starting another.\nOrdinary section markers and headings do not end a quicksheet.\nMarkers inside fenced code examples are literal text.']
        ] : [
            ['Headings 1–6', '# Heading\n## Heading\n### Heading\n#### Heading\n##### Heading\n###### Heading'],
            ['Bold', '**bold text**'], ['Italic', '*italic text*'],
            ['Underline', '<u>underlined text</u>'],
            ['Bold italic', '***bold italic text***'], ['Strikethrough', '~~deleted text~~'],
            ['Formatting shortcuts', 'See Card Forge Studio Options > Key Map > Manual Editor for current formatting shortcuts. Use Command instead of Ctrl on Mac.'],
            ['Bulleted list', '- First item\n- Second item'],
            ['Numbered list', '1. First item\n2. Second item'],
            ['Nested list', '- First item\n  - Nested item'],
            ['Quotation', '> Quoted text'], ['Inline code', '`code`'],
            ['Code block', '```lua\nprint("Hello")\n```'],
            ['Separator', '---'], ['Link', '[Link text](https://example.com)'],
            ['Image', '![Image description](Images/picture.png)'],
            ['Image paths', '![Game image](PATH_GAME() + "/Images/picture.png")\n![Card-set image](PATH_CARDSET("Alpha") + "/Images/Bun/Aisling.png")\n\nNames match exactly. Paths are relative to the selected root. Web export bundles referenced images as separate files.'],
            ['Alignment', '<Container contentalign="center">\nDawn → Noon → Dusk\n</Container>\n\nUse Left, Center, or Right on a paragraph, standalone image, or table. Select an entire Container to move its box within its parent. Explicit x and y take priority. Use align for the box and contentalign for the contents.'],
            ['Containers and layers', '<Container width="400" height="300" align="center">\n\n<Container x="0" y="0" width="100%">\n![Background](Images/background.png)\n</Container>\n\n<Container x="60%" y="10%" width="30%">\n![Bun](Images/bun.png)\n</Container>\n\n<Container x="5%" y="80%" width="90%">\n**A little trouble goes a long way.**\n</Container>\n\n</Container>'],
            ['Container sizing', 'Containers accept width, height, x, y, and align="left|center|right".\nNumbers are pixels; percentages use the immediate parent.\nPositioned children need a parent with explicit width and height.\nLater positioned children appear on top. Without x or y, content flows normally.\nContainers hold Markdown and other containers inside the surrounding section. Keep each tag on its own line.\nContent beyond the container edges is clipped, including images and text.\nPDF keeps each outer container together: it must fit on one page.'],
            ['Container text style, background and padding', '<Container width="400" background="#000000B3" style="ManualWhite" padding="14">\nText using your named ManualWhite style on translucent black.\n</Container>\n\nAll three settings are optional. No background means transparent.\nbackground: #RRGGBB (opaque) or #RRGGBBAA. Alpha 00 is transparent; FF is opaque; B3 is about 70% opaque.\nstyle: a named game text style or alias, created in the Style Editor. ManualWhite is an example name; create it first.\nSets the default for body text. Headings, code blocks, glossary links and explicit styles keep their formatting.\nNested containers inherit the default unless they specify their own style. Outside text is unchanged.\nThe old text color attribute is replaced by style.\npadding: nonnegative pixels between content and edges.'],
            ['Container glossary style', '<Container background="#000000B3" style="ManualWhite" glossary="ManualGlossaryLight" padding="14">\nA Bun starts the Interval.\n</Container>\n\nglossary is an optional named style or alias for linked glossary terms inside this container.\nCreate the named style first. With no override, glossary links keep their normal appearance.\nNested containers inherit this setting and can choose another glossary style.\nExplicit named styles within a link still take precedence. Definition popups and ordinary links are unchanged.'],
            ['Container shapes', '<Container width="400" height="250" shape="rounded" radius="20">\n![Picture](Images/picture.png)\n</Container>\n\n<Container width="200" height="200" shape="circle">\n![Portrait](Images/portrait.png)\n</Container>\n\nshape="rectangle" is the default. shape="rounded" uses radius in pixels (default 16).\nLarge radii are limited to half the shorter side. radius is only used with rounded.\nshape="circle" requires equal width and height in pixels.\nBoth the background and content follow the shape. Clipping works without a background.'],
            ['Editor indentation', 'Tab inserts four spaces at the caret, or indents selected lines by four spaces.\nShift+Tab removes up to four leading spaces (or one existing tab).\nIndentation participates in Undo and Redo.\nFour leading spaces can create a Markdown code block; keep Container tags within three leading spaces.'],
            ['Table', '| Left | Center | Right |\n| :--- | :---: | ---: |\n| A | B | C |'],
            ['Literal punctuation', '\\*This is not italic\\*'],
            ['Line break', 'End a line with two spaces,\nthen start the next line.'],
            ['Glossary entry', '(( Bun ))\n[[ Bunny | Buns | Bunnies ]]\n\nAny Markdown definition content, until the next ((Entry Name)).\nThe alias line is optional; use the separator set in this glossary.'],
            ['Glossary settings (current defaults)', window.CFSManual.snapshot().glossaryTemplate],
            ['Glossary link (Card Forge Studio)', '<G>Bun</G>\n<G text="this definition">Bun</G>'],
            ['Exclude automatic glossary links', '<GX>Dog</GX>\nDisplays Dog without an automatic glossary link.'],
            ['Named text style (Card Forge Studio)', '<StyleName>text</StyleName>\n<:StyleName>text</:StyleName>'],
            ['Anchor (Card Forge Studio)', '<a id="my-anchor"></a>'],
            ['Link to an anchor', '[Jump here](#my-anchor)\n[Another page](chapter.md#my-anchor)'],
            ['Reserved Tags', 'These tags have built-in meanings in the manual.\n\n<G>Bun</G>       Link to a glossary entry\n<GX>Bun</GX>     Skip automatic glossary linking\n<sup>2</sup>     Superscript\n<u>text</u>      Underline\n\nIf a style shares a tag name, add a colon to both tags.\nFor example, <:sup>text</:sup> applies the style named sup.']
        ];
        for (const [name, example] of examples) {
            const label = document.createElement('strong'); label.textContent = name;
            const heading = document.createElement('div'); heading.className = 'markdown-example-heading';
            const copy = document.createElement('button'); copy.type = 'button'; copy.className = 'btn btn-sm btn-outline-secondary'; copy.textContent = 'Copy';
            copy.setAttribute('aria-label', 'Copy ' + name + ' example');
            const sample = document.createElement('pre');
            const code = document.createElement('code'); code.textContent = example;
            let resetTimer;
            copy.addEventListener('click', async () => {
                clearTimeout(resetTimer); copy.disabled = true;
                try {
                    await navigator.clipboard.writeText(example);
                    copy.textContent = 'Copied';
                } catch (_) {
                    const selection = window.getSelection(), range = document.createRange();
                    range.selectNodeContents(code); selection.removeAllRanges(); selection.addRange(range);
                    copy.textContent = 'Press Ctrl+C';
                } finally {
                    copy.disabled = false;
                    resetTimer = setTimeout(() => { copy.textContent = 'Copy'; }, 2500);
                }
            });
            heading.append(label, copy); sample.append(code); content.append(heading, sample);
        }
        help.tabIndex = 0;
        help.classList.add('markdown-help');
        help.setAttribute('aria-label', quicksheet ? 'Quicksheet syntax help' : 'Markdown syntax help');
        const popup = bootstrap.Popover.getOrCreateInstance(help, {
            trigger: 'manual', container: 'body', placement: 'bottom', html: true,
            title: quicksheet ? 'Quicksheets' : 'Markdown Quick Reference', content, customClass: 'markdown-help-popup'
        });
        let hideTimer;
        function showHelp() { clearTimeout(hideTimer); popup.show(); }
        function hideHelp() {
            clearTimeout(hideTimer);
            hideTimer = setTimeout(() => {
                const panel = document.getElementById(help.getAttribute('aria-describedby'));
                if (!panel?.contains(document.activeElement)) popup.hide();
            }, 200);
        }
        help.addEventListener('mouseenter', showHelp);
        help.addEventListener('mouseleave', hideHelp);
        help.addEventListener('focus', showHelp);
        help.addEventListener('blur', hideHelp);
        help.addEventListener('inserted.bs.popover', () => {
            const panel = document.getElementById(help.getAttribute('aria-describedby'));
            panel.tabIndex = 0;
            panel.addEventListener('mouseenter', () => clearTimeout(hideTimer));
            panel.addEventListener('mouseleave', hideHelp);
            panel.addEventListener('focusin', () => clearTimeout(hideTimer));
            panel.addEventListener('focusout', hideHelp);
        });
        document.addEventListener('keydown', event => {
            if (window.CFSKeybinds?.matches('Manual Help', 'Dismiss', event)) { clearTimeout(hideTimer); popup.hide(); }
        });
    }
    const actions = [
        ['h1', 'H1'], ['h2', 'H2'], ['h3', 'H3'], ['h4', 'H4'], ['h5', 'H5'], ['h6', 'H6'],
        ['align-left', 'Align left'], ['align-center', 'Align center'], ['align-right', 'Align right'],
        ['numbered', 'Numbered list'], ['link', 'Link'], ['image', 'Image'], ['container', 'Container'],
        ['block', 'Code block'], ['rule', 'Separator'], ['table', 'Table']
    ];
    for (const [action, label] of actions) {
        const button = document.createElement('button'); button.type = 'button';
        button.className = 'btn btn-sm btn-outline-light'; button.textContent = label;
        button.dataset.manualMarkdown = action; tools.append(button);
    }
    const underline = document.createElement('button');
    underline.type = 'button'; underline.className = 'btn btn-sm btn-outline-light';
    underline.dataset.wrapMarkdown = 'underline';
    tools.querySelector('[data-wrap-markdown="italic"]').after(underline);
    // Move existing controls without replacing their handlers or selection behavior.
    document.addEventListener('DOMContentLoaded', () => {
        const icons = {
            'align-left': '<path d="M3 4h18M3 9h11M3 14h18M3 19h11"/>',
            'align-center': '<path d="M3 4h18M7 9h10M3 14h18M7 19h10"/>',
            'align-right': '<path d="M3 4h18M10 9h11M3 14h18M10 19h11"/>',
            underline: '<path d="M6 3v8a6 6 0 0 0 12 0V3M4 21h16"/>',
            bullet: '<circle cx="4" cy="5" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="19" r="1"/><path d="M9 5h12M9 12h12M9 19h12"/>',
            numbered: '<path d="M3 3h1v5M3 8h2M2 13c0-3 4-3 4 0 0 2-4 3-4 6h4M10 5h11M10 12h11M10 19h11"/>',
            quote: '<path d="M5 5h5v7H5v-7zm0 7c0 4 1 5 4 6M14 5h5v7h-5v-7zm0 7c0 4 1 5 4 6"/>',
            link: '<path d="m10 13 4-4M8 16l-1 1a4 4 0 0 1-6-6l4-4a4 4 0 0 1 6 0M16 8l1-1a4 4 0 0 1 6 6l-4 4a4 4 0 0 1-6 0" transform="translate(0 -1)"/>',
            image: '<rect x="3" y="3" width="18" height="18" rx="2"/><circle cx="8" cy="8" r="2"/><path d="m3 18 6-6 4 4 3-3 5 5"/>',
            container: '<rect x="2" y="2" width="20" height="20" rx="2" stroke-dasharray="3 2"/><rect x="5" y="5" width="9" height="8" rx="1"/><rect x="10" y="11" width="9" height="8" rx="1"/>',
            table: '<rect x="3" y="3" width="18" height="18" rx="2"/><path d="M3 9h18M3 15h18M9 3v18M15 3v18"/>',
            rule: '<path d="M3 12h18M7 5h10M7 19h10"/>',
            code: '<path d="m8 7-5 5 5 5m8-10 5 5-5 5m-3-13-2 20"/>',
            block: '<rect x="2" y="3" width="20" height="18" rx="2"/><path d="m8 9-3 3 3 3m8-6 3 3-3 3M13 8l-2 8"/>',
            glossary: '<path d="M12 5C9 3 5 3 2 4v15c3-1 7-1 10 1 3-2 7-2 10-1V4c-3-1-7-1-10 1v15M5 8h4M5 12h4M15 8h4M15 12h4"/>',
            anchor: '<circle cx="12" cy="5" r="2"/><path d="M12 7v14M8 11h8M3 14v3c0 0 3 4 9 4s9-4 9-4v-3M3 17l3-2M21 17l-3-2"/>',
            anchorLink: '<circle cx="15" cy="5" r="2"/><path d="M15 7v14M12 10h6M9 16v2c0 0 2 3 6 3s6-3 6-3v-2M2 11h7M6 8l3 3-3 3"/>',
            appearance: '<path d="M12 3a9 9 0 1 0 0 18h1a2 2 0 0 0 2-2c0-1-1-2-1-3s1-2 2-2h2a3 3 0 0 0 3-3c0-5-4-8-9-8Z"/><circle cx="7" cy="9" r="1"/><circle cx="11" cy="6" r="1"/><circle cx="16" cy="7" r="1"/><circle cx="6" cy="14" r="1"/>'
        };
        const definitions = [
            ['bold', 'Bold', '**text**', 'B'], ['italic', 'Italic', '*text*', 'I'], ['underline', 'Underline', '<u>text</u>'], ['strike', 'Strikethrough', '~~text~~', 'S'],
            ...['left', 'center', 'right'].map(side => ['align-' + side, 'Align ' + side, '<Container contentalign="' + side + '">']),
            ['bullet', 'Bulleted list', '- Item'], ['numbered', 'Numbered list', '1. Item'], ['quote', 'Blockquote', '> Quote'],
            ['code', 'Inline code', '`code`'], ['block', 'Code block', '```\ncode\n```'],
            ['link', 'Insert link', '[text](URL)'], ['image', 'Insert image — see Image paths in Markdown help', '![description](Images/file.png)'],
            ['container', 'Insert container — see Container sizing, text and glossary styles, background, and shapes in Markdown help', '<Container width="400" height="300" align="center">\ncontent\n</Container>'],
            ['table', 'Insert table', '| Heading |\n| --- |\n| Value |'], ['rule', 'Horizontal rule', '---']
        ];
        for (let level = 1; level <= 6; level++) definitions.push(['h' + level, 'Heading ' + level, '#'.repeat(level) + ' Heading']);
        for (const [action, label, syntax, letter] of definitions) {
            const button = tools.querySelector('[data-wrap-markdown="' + action + '"], [data-manual-markdown="' + action + '"]');
            if (!button) continue;
            button.title = label + '\n' + syntax;
            const binding = {bold: 'Bold', italic: 'Italic', underline: 'Underline', strike: 'Strike'}[action];
            const updateShortcut = () => {
                button.title = label + '\n' + syntax;
                if (binding) button.title += '\n' + (window.CFSKeybinds.get('Manual Editor', binding) || 'Unassigned') + ' (Command on Mac)';
            };
            updateShortcut(); document.addEventListener('manual-editor-options', updateShortcut);
            button.setAttribute('aria-label', label);
            button.classList.add('markdown-control');
            if (letter) {
                button.textContent = letter;
                button.classList.add('markdown-' + action);
            } else if (icons[action]) {
                button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + icons[action] + '</svg>';
            }
        }
        const groups = [
            ['Headings', '[data-manual-markdown^="h"]'],
            ['Text formatting', '[data-wrap-markdown="bold"], [data-wrap-markdown="italic"], [data-wrap-markdown="underline"], [data-wrap-markdown="strike"]'],
            ['Alignment', '[data-manual-markdown^="align-"]'],
            ['Lists and quotations', '[data-wrap-markdown="bullet"]', '[data-manual-markdown="numbered"]', '[data-wrap-markdown="quote"]'],
            ['Code', '[data-wrap-markdown="code"]', '[data-manual-markdown="block"]'],
            ['Insert', '[data-manual-markdown="link"]', '[data-manual-markdown="image"]', '[data-manual-markdown="container"]', '[data-manual-markdown="table"]', '[data-manual-markdown="rule"]'],
            ['Manual references', '[data-glossary-tag]', '#insert-anchor', '#insert-anchor-link']
        ];
        for (const [label, ...selectors] of groups) {
            const group = document.createElement('div');
            group.className = 'markdown-tool-group'; group.setAttribute('role', 'group'); group.setAttribute('aria-label', label);
            for (const selector of selectors) group.append(...tools.querySelectorAll(selector));
            tools.append(group);
        }
        const manualReferences = [
            ['[data-glossary-tag]', 'Glossary link', '<G>Term</G>\nWhen automatic glossary linking is enabled, matching terms and aliases link automatically in body text—no tags needed. Use this optional tag to add a link manually with a glossary term or alias. Custom text: <G text="this definition">Term</G>. Suppress automatic linking: <GX>Term</GX>.', 'glossary'],
            ['#insert-anchor', 'Insert anchor', '<a id="name"></a>', 'anchor'],
            ['#insert-anchor-link', 'Link to anchor', '[text](#name)', 'anchorLink']
        ];
        for (const [selector, label, syntax, icon] of manualReferences) {
            const button = tools.querySelector(selector);
            if (button) {
                button.title = label + '\n' + syntax; button.setAttribute('aria-label', label);
                button.classList.add('markdown-control');
                button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + icons[icon] + '</svg>';
            }
        }
        const helpGroup = document.createElement('div');
        helpGroup.className = 'toolbar-help-section markdown-reference-group';
        helpGroup.setAttribute('role', 'group'); helpGroup.setAttribute('aria-label', 'Markdown and Quicksheets help');
        const appearanceGroup = document.createElement('div');
        appearanceGroup.className = 'toolbar-help-section editor-appearance-group';
        appearanceGroup.setAttribute('role', 'group'); appearanceGroup.setAttribute('aria-label', 'Appearance');
        for (const button of tools.querySelectorAll(':scope > button')) {
            button.title = 'Appearance'; button.setAttribute('aria-label', 'Appearance');
            button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + icons.appearance + '</svg>';
            appearanceGroup.append(button);
        }
        if (markdownHelp) helpGroup.append(markdownHelp);
        helpGroup.append(quicksheetHelp);
        const fileRow = document.querySelector('.admin-editor-toolbar');
        const fileHelp = fileRow.querySelector('.toolbar-help-section');
        fileRow.insertBefore(appearanceGroup, fileHelp); fileRow.insertBefore(helpGroup, fileHelp);
    });
    tools.addEventListener('mousedown', event => { if (event.target.closest('[data-manual-markdown]')) event.preventDefault(); });
    tools.addEventListener('click', event => {
        const button = event.target.closest('[data-manual-markdown]'); if (!button) return;
        const action = button.dataset.manualMarkdown;
        if (selectionKey() !== activeSelection) captureEditorSelection();
        let ranges = mergeEditorSelections(editorSelections.map(range => ({...range})));
        if (!ranges.length) ranges = [{start: editor.selectionStart, end: editor.selectionEnd}];
        const original = editor.value;
        const alignment = action.startsWith('align-') && action.slice(6);
        if (alignment) {
            const lineStart = offset => offset ? original.lastIndexOf('\n', offset - 1) + 1 : 0;
            const lineEnd = offset => {
                const end = original.indexOf('\n', offset);
                return end < 0 ? original.length : end;
            };
            const boundary = /^ {0,3}(?:<\/?Container\b|#{1,6}\s|`{3,}|~{3,}|(?:[-*_]\s*){3,}$)|^\s*$/;
            ranges = mergeEditorSelections(ranges.map(({start, end}) => {
                end = lineEnd(Math.max(start, end - 1));
                start = lineStart(start);
                const text = original.slice(start, end);
                const block = line => /^\s*!\[/.test(line) ? 'image' : line.includes('|') ? 'table' : 'text';
                const adjacent = line => !boundary.test(line) && block(text) !== 'image' && block(line) === block(text);
                if (!boundary.test(text)) {
                    while (start && adjacent(original.slice(lineStart(start - 1), start - 1))) start = lineStart(start - 1);
                    while (end < original.length && adjacent(original.slice(end + 1, lineEnd(end + 1)))) end = lineEnd(end + 1);
                    if (start && /^ {0,3}<Container contentalign="(left|center|right)">$/.test(original.slice(lineStart(start - 1), start - 1))
                        && original.slice(end + 1, lineEnd(end + 1)).trim() === '</Container>') {
                        start = lineStart(start - 1);
                        end = lineEnd(end + 1);
                    }
                }
                return {start, end};
            }));
        }
        let url, table;
        if (action === 'link' || action === 'image') {
            url = prompt(action === 'image' ? 'Image URL, Images/path, or PATH_GAME() / PATH_CARDSET("Name") shorthand (see Markdown help):' : 'Link URL or #anchor:', action === 'image' ? 'Images/' : 'https://');
            if (url === null) return;
            url = url.trim(); if (!url || /[\r\n<>]/.test(url)) return;
        }
        if (action === 'table') {
            const input = prompt('Table columns and data rows (for example 3 x 4):', '3 x 3');
            if (input === null) return;
            const match = /^\s*(\d+)\s*[x×,]\s*(\d+)\s*$/.exec(input);
            if (!match || +match[1] < 1 || +match[1] > 20 || +match[2] < 1 || +match[2] > 100) { alert('Use 1–20 columns and 1–100 rows.'); return; }
            const columns = +match[1], rows = +match[2];
            const alignment = prompt('Column alignment: left, center, or right', 'left');
            if (alignment === null) return;
            const separator = {left: ':---', center: ':---:', right: '---:'}[alignment.trim().toLowerCase()];
            if (!separator) { alert('Choose left, center, or right.'); return; }
            const row = values => '| ' + values.join(' | ') + ' |';
            table = row(Array.from({length: columns}, (_, i) => 'Heading ' + (i + 1))) + '\n' + row(Array(columns).fill(separator)) + '\n' + Array(rows).fill(row(Array(columns).fill(' '))).join('\n');
        }
        if (/^h[1-6]$/.test(action) || action === 'numbered') {
            ranges = mergeEditorSelections(ranges.map(({start, end}) => ({start: original.lastIndexOf('\n', start - 1) + 1, end: original.indexOf('\n', Math.max(start, end - 1)) < 0 ? original.length : original.indexOf('\n', Math.max(start, end - 1))})));
        }
        function transform(text) {
            if (alignment) {
                const opening = /^ {0,3}<Container\b[^>\n]*>/;
                if (opening.test(text)) {
                    return text.replace(opening, tag => {
                        const key = /^ *<Container contentalign="[^"]+">$/.test(tag) ? 'contentalign' : 'align';
                        const attribute = new RegExp(' ' + key + '="[^"]+"');
                        const value = ' ' + key + '="' + alignment + '"';
                        return attribute.test(tag) ? tag.replace(attribute, value) : tag.slice(0, -1) + value + '>';
                    });
                }
                return '<Container contentalign="' + alignment + '">\n' + text + '\n</Container>';
            }
            if (/^h[1-6]$/.test(action)) return text.split('\n').map(line => '#'.repeat(+action[1]) + ' ' + line.replace(/^#{1,6}\s+/, '')).join('\n');
            if (action === 'numbered') return text.split('\n').map((line, i) => (i + 1) + '. ' + line.replace(/^\s*(?:[-+*]|\d+[.)])\s+/, '')).join('\n');
            if (action === 'link' || action === 'image') return (action === 'image' ? '!' : '') + '[' + (text || (action === 'image' ? 'Image description' : 'Link text')) + '](<' + url + '>)';
            if (action === 'container') return '\n\n<Container width="400" height="300" align="center">\n\n' + text + '\n\n</Container>\n\n';
            if (action === 'block') { const fences = text.match(/`+/g) || []; const fence = '`'.repeat(Math.max(3, ...fences.map(run => run.length + 1))); return '\n' + fence + '\n' + text + '\n' + fence + '\n'; }
            if (action === 'rule') return text + '\n\n---\n\n';
            return text + (text ? '\n\n' : '\n') + table + '\n';
        }
        const first = ranges[0].start, last = ranges[ranges.length - 1].end;
        let replacement = '', position = first;
        for (const range of ranges) { replacement += original.slice(position, range.start) + transform(original.slice(range.start, range.end)); position = range.end; }
        if (alignment) {
            if (ranges.some(({start, end}) => /^ {0,3}#{1,6}\s/m.test(original.slice(start, end)))) {
                alert('Use Appearance to align section headings.'); return;
            }
            if (original.slice(first, last) === replacement) return;
            try { window.CFSManualContainers.parse(original.slice(0, first) + replacement + original.slice(last)); }
            catch (error) { alert(error.message); return; }
        }
        window.CFSManualEditing.before();
        editor.focus({preventScroll: true}); editor.setRangeText(replacement, first, last, 'end');
        if (alignment && ranges.length === 1) {
            if (first === last) {
                const caret = first + replacement.indexOf('\n') + 1;
                editor.setSelectionRange(caret, caret);
            } else editor.setSelectionRange(first, first + replacement.length);
        }
        if (action === 'container' && ranges.length === 1 && first === last) {
            const caret = first + replacement.indexOf('>') + 3;
            editor.setSelectionRange(caret, caret);
        }
        editorSelections = []; selectionBase = []; activeSelection = selectionKey(); drawEditorSelections(); changed();
    });
})();
