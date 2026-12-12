'use strict';
/* One document history for typing and all content toolbar mutations. */
(() => {
    const toolbar = document.createElement('div'); toolbar.className = 'manual-edit-commands markdown-tool-group'; toolbar.setAttribute('role', 'group'); toolbar.setAttribute('aria-label', 'Edit document');
    const buttons = {};
    const icons = {
        undo: '<path d="M9 5 3 10l6 5M3 10h11a6 6 0 0 1 0 12" transform="translate(0 -2)"/>',
        redo: '<path d="m15 5 6 5-6 5m6-5H10a6 6 0 0 0 0 12" transform="translate(0 -2)"/>',
        cut: '<circle cx="6" cy="6" r="3"/><circle cx="6" cy="18" r="3"/><path d="m8 8 13 13M8 16 21 3"/>',
        copy: '<rect x="8" y="8" width="13" height="13" rx="2"/><path d="M16 5V3H3v13h2"/>',
        paste: '<rect x="7" y="3" width="10" height="4" rx="1"/><path d="M7 5H4v16h16V5h-3M8 11h8M8 15h8"/>',
        all: '<rect x="3" y="3" width="18" height="18" rx="1" stroke-dasharray="2 3"/><path d="M7 8h10M7 12h10M7 16h10"/>'
    };
    for (const [id, title, action] of [['undo', 'Undo', 'Undo'], ['redo', 'Redo', 'Redo'], ['cut', 'Cut', 'Cut'], ['copy', 'Copy', 'Copy'], ['paste', 'Paste', 'Paste'], ['all', 'Select all', 'SelectAll']]) {
        const shortcut = window.CFSKeybinds.get('Manual Editor', action) || 'Unassigned';
        const button = document.createElement('button'); button.type = 'button'; button.className = 'btn btn-sm btn-outline-light markdown-control'; button.setAttribute('aria-label', title); button.title = title + ' (' + shortcut + ')';
        button.innerHTML = '<svg viewBox="0 0 24 24" aria-hidden="true" focusable="false" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round">' + icons[id] + '</svg>';
        button.dataset.editCommand = id; toolbar.append(button); buttons[id] = button;
        document.addEventListener('manual-editor-options', () => { button.title = title + ' (' + (window.CFSKeybinds.get('Manual Editor', action) || 'Unassigned') + ')'; });
    }
    document.addEventListener('DOMContentLoaded', () => queueMicrotask(() => {
        const tools = document.querySelector('.markdown-tools');
        tools.insertBefore(toolbar, tools.querySelector('.markdown-reference-group'));
    }));
    const panel = document.createElement('div'); panel.className = 'manual-find-panel'; panel.hidden = true;
    panel.innerHTML = '<label>Find <input type="text" data-find aria-label="Find text"></label><label>Replace <input type="text" data-replace aria-label="Replacement text"></label><label><input type="checkbox" data-case> Match case</label><button type="button" data-action="previous">Previous</button><button type="button" data-action="next">Next</button><button type="button" data-action="replace">Replace</button><button type="button" data-action="replace-all">Replace all</button><button type="button" data-action="close" aria-label="Close find and replace">Close</button><span role="status" aria-live="polite"></span>';
    document.querySelector('.editor-tools-bar').after(panel);
    const findField = panel.querySelector('[data-find]'), replaceField = panel.querySelector('[data-replace]'), matchCase = panel.querySelector('[data-case]'), status = panel.querySelector('[role="status"]');
    let entries = [], position = 0, restoring = false, currentText = '';
    const snapshot = (nativeInput = false) => ({start: editor.selectionStart, end: editor.selectionEnd, direction: editor.selectionDirection, top: editor.scrollTop, left: editor.scrollLeft, ranges: nativeInput ? [] : editorSelections.map(range => ({...range}))});
    function update() { buttons.undo.disabled = position === 0; buttons.redo.disabled = position === entries.length - 1; }
    function reset() { currentText = editor.value; entries = [{...snapshot(), patch: null}]; position = 0; update(); }
    function before() {
        if (!restoring && currentText === editor.value) entries[position] = {...snapshot(), patch: entries[position].patch};
    }
    /** Store only the changed span; history still has the same 200-state boundary. */
    function record(nativeInput = false) {
        const text = editor.value;
        if (restoring || currentText === text) return;
        let first = 0, oldEnd = currentText.length, newEnd = text.length;
        const limit = Math.min(oldEnd, newEnd);
        // Chunk comparisons avoid scanning an unchanged document character by character.
        while (first + 1024 <= limit && currentText.slice(first, first + 1024) === text.slice(first, first + 1024)) first += 1024;
        while (first < limit && currentText.charCodeAt(first) === text.charCodeAt(first)) first++;
        while (oldEnd - first >= 1024 && newEnd - first >= 1024 && currentText.slice(oldEnd - 1024, oldEnd) === text.slice(newEnd - 1024, newEnd)) { oldEnd -= 1024; newEnd -= 1024; }
        while (oldEnd > first && newEnd > first && currentText.charCodeAt(oldEnd - 1) === text.charCodeAt(newEnd - 1)) { oldEnd--; newEnd--; }
        const patch = {start: first, removed: currentText.slice(first, oldEnd), inserted: text.slice(first, newEnd)};
        entries.splice(position + 1); entries.push({...snapshot(nativeInput), patch}); position++; currentText = text;
        if (entries.length > 200) { entries.shift(); entries[0].patch = null; position--; }
        update();
    }
    function travel(delta) {
        const target = position + delta; if (target < 0 || target >= entries.length) return;
        before();
        const patch = entries[delta < 0 ? position : target].patch;
        const remove = delta < 0 ? patch.inserted : patch.removed;
        const insert = delta < 0 ? patch.removed : patch.inserted;
        currentText = currentText.slice(0, patch.start) + insert + currentText.slice(patch.start + remove.length);
        position = target; const state = entries[position]; restoring = true;
        try {
            editor.value = currentText; editor.focus({preventScroll: true}); editor.setSelectionRange(state.start, state.end, state.direction);
            editor.dispatchEvent(new Event('input', {bubbles: true}));
            editorSelections = state.ranges.map(range => ({...range})); selectionBase = []; activeSelection = selectionKey(); drawEditorSelections();
            editor.scrollTop = state.top; editor.scrollLeft = state.left;
        } finally { restoring = false; update(); }
    }
    function replace(text, start = editor.selectionStart, end = editor.selectionEnd) {
        before(); editor.setRangeText(text, start, end, 'select'); editor.focus({preventScroll: true});
        editor.dispatchEvent(new Event('input', {bubbles: true}));
    }
    function openFind() {
        bootstrap.Tab.getOrCreateInstance(document.querySelector('[data-bs-target="#editor-tab"]')).show();
        panel.hidden = false;
        if (editor.selectionEnd > editor.selectionStart) findField.value = editor.value.slice(editor.selectionStart, editor.selectionEnd);
        findField.focus(); findField.select();
    }
    function matches() {
        if (!findField.value) return [];
        const expression = new RegExp(findField.value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&'), matchCase.checked ? 'g' : 'gi');
        return [...editor.value.matchAll(expression)].map(match => ({start: match.index, end: match.index + match[0].length}));
    }
    function find(backward = false) {
        const found = matches();
        if (!found.length) { status.textContent = findField.value ? 'No matches' : 'Enter text to find'; return; }
        const target = backward ? found.slice().reverse().find(item => item.start < editor.selectionStart) || found[found.length - 1] : found.find(item => item.start >= editor.selectionEnd && (item.start !== editor.selectionStart || item.end !== editor.selectionEnd)) || found[0];
        editor.focus({preventScroll: true}); editor.setSelectionRange(target.start, target.end); captureEditorSelection();
        // Approximate vertical placement; the selection remains the exact match.
        const rows = editor.value.slice(0, target.start).split('\n').length - 1;
        const lineHeight = parseFloat(getComputedStyle(editor).lineHeight) || 20; editor.scrollTop = Math.max(0, rows * lineHeight - editor.clientHeight / 2);
        status.textContent = (found.indexOf(target) + 1) + ' of ' + found.length;
    }
    panel.addEventListener('click', event => {
        const action = event.target.dataset.action;
        if (action === 'close') { panel.hidden = true; editor.focus(); }
        if (action === 'next' || action === 'previous') find(action === 'previous');
        if (action === 'replace') {
            const selected = matches().find(item => item.start === editor.selectionStart && item.end === editor.selectionEnd);
            if (selected) replace(replaceField.value, selected.start, selected.end);
            find();
        }
        if (action === 'replace-all') {
            const found = matches(); if (!found.length) { status.textContent = 'No matches'; return; }
            let text = editor.value;
            for (const item of found.slice().reverse()) text = text.slice(0, item.start) + replaceField.value + text.slice(item.end);
            replace(text, 0, editor.value.length); status.textContent = 'Replaced ' + found.length + ' matches';
        }
    });
    panel.addEventListener('keydown', event => {
        if (window.CFSKeybinds.matches('Find Bar', 'Close', event)) { event.preventDefault(); panel.hidden = true; editor.focus(); }
        if (window.CFSKeybinds.matches('Find Bar', 'Next', event)) { event.preventDefault(); find(false); }
        if (window.CFSKeybinds.matches('Find Bar', 'Previous', event)) { event.preventDefault(); find(true); }
    });
    toolbar.addEventListener('mousedown', event => { if (event.target.closest('button')) event.preventDefault(); });
    toolbar.addEventListener('click', async event => {
        const action = event.target.closest('[data-edit-command]')?.dataset.editCommand; if (!action) return;
        if (action === 'undo') return travel(-1); if (action === 'redo') return travel(1);
        if (action === 'all') { editor.focus(); editor.select(); captureEditorSelection(); return; }
        const start = editor.selectionStart, end = editor.selectionEnd, original = editor.value;
        try {
            if (action === 'paste') {
                const text = await navigator.clipboard.readText();
                if (editor.value !== original || editor.selectionStart !== start || editor.selectionEnd !== end) throw new Error('Selection changed while reading the clipboard. Paste again.');
                replace(text, start, end);
            } else if (start !== end) {
                await navigator.clipboard.writeText(original.slice(start, end));
                if (action === 'cut') {
                    if (editor.value !== original || editor.selectionStart !== start || editor.selectionEnd !== end) throw new Error('Selection changed while copying. Cut again.');
                    replace('', start, end);
                }
            }
        } catch (error) { showNotice('Clipboard action unavailable: ' + error.message + ' Check the clipboard shortcuts in Options > Key Map.', true); editor.focus(); }
    });
    editor.addEventListener('beforeinput', event => {
        if (event.inputType === 'historyUndo' || event.inputType === 'historyRedo') { event.preventDefault(); travel(event.inputType === 'historyUndo' ? -1 : 1); }
        else before();
    });
    editor.addEventListener('keydown', event => {
        if (event.key === 'Tab' && !event.ctrlKey && !event.metaKey && !event.altKey && !event.isComposing) {
            event.preventDefault();
            const original = editor.value;
            let ranges = mergeEditorSelections(editorSelections.map(range => ({...range})));
            if (selectionKey() !== activeSelection || !ranges.length) ranges = [{start: editor.selectionStart, end: editor.selectionEnd}];
            const edits = [];
            const lines = new Set();
            for (const range of ranges) {
                if (range.start === range.end && !event.shiftKey) {
                    edits.push({start: range.start, removed: 0, text: '    '});
                    continue;
                }
                let start = original.slice(0, range.start).lastIndexOf('\n') + 1;
                while (start <= Math.max(range.start, range.end - 1)) {
                    lines.add(start);
                    const next = original.indexOf('\n', start);
                    if (next < 0) break;
                    start = next + 1;
                }
            }
            for (const start of lines) {
                const removed = event.shiftKey ? (/^ {1,4}|^\t/.exec(original.slice(start))?.[0].length || 0) : 0;
                edits.push({start, removed, text: event.shiftKey ? '' : '    '});
            }
            edits.sort((left, right) => left.start - right.start);
            const offset = point => point + edits.reduce((total, edit) => total + (edit.start <= point ? edit.text.length - Math.min(edit.removed, point - edit.start) : 0), 0);
            const selections = ranges.map(range => ({start: offset(range.start), end: offset(range.end)}));
            let text = original;
            for (const edit of edits.slice().reverse()) text = text.slice(0, edit.start) + edit.text + text.slice(edit.start + edit.removed);
            if (text === original) return;
            before();
            const top = editor.scrollTop, left = editor.scrollLeft;
            editor.value = text;
            editor.setSelectionRange(selections[0].start, selections[0].end);
            editorSelections = selections; selectionBase = []; activeSelection = selectionKey();
            changed(); drawEditorSelections();
            editor.scrollTop = top; editor.scrollLeft = left;
            return;
        }
        const match = action => window.CFSKeybinds.matches('Manual Editor', action, event);
        if (match('Undo')) { event.preventDefault(); travel(-1); return; }
        if (match('Redo') || match('RedoAlternate')) { event.preventDefault(); travel(1); return; }
        for (const [action, command] of Object.entries({Cut: 'cut', Copy: 'copy', Paste: 'paste', SelectAll: 'all'})) {
            if (match(action)) {
                // Preserve browser-native clipboard access for standard chords.
                const native = {Cut: 'x', Copy: 'c', Paste: 'v', SelectAll: 'a'}[action];
                if ((event.ctrlKey || event.metaKey) && !event.shiftKey && !event.altKey && event.key.toLowerCase() === native) return;
                event.preventDefault(); toolbar.querySelector('[data-edit-command="' + command + '"]').click(); return;
            }
        }
        // Do not leave reassigned browser editing shortcuts active as hidden aliases.
        if ((event.ctrlKey || event.metaKey) && !event.altKey && ['x', 'c', 'v', 'a', 'z', 'y'].includes(event.key.toLowerCase())) event.preventDefault();
    });
    document.addEventListener('keydown', event => {
        const replace = window.CFSKeybinds.matches('Manual Editor', 'Replace', event);
        if (!replace && !window.CFSKeybinds.matches('Manual Editor', 'Find', event)) return;
        event.preventDefault(); event.stopImmediatePropagation();
        openFind(); if (replace) replaceField.focus();
    }, true);
    window.CFSManualEditing = {before, record, reset}; reset();
})();
