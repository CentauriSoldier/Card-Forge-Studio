'use strict';

// Lua owns defaults and persistence. JavaScript only consumes immutable snapshots.
(() => {
    const freeze = value => {
        if (value && typeof value === 'object') { Object.values(value).forEach(freeze); Object.freeze(value); }
        return value;
    };
    let bindings = freeze(window.CFSManual.snapshot().keybindings || {});
    const chord = event => {
        const names = {ArrowLeft: 'Left', ArrowRight: 'Right', ArrowUp: 'Up', ArrowDown: 'Down', ' ': 'Space'};
        let key = names[event.key] || event.key;
        if (event.shiftKey && event.code) {
            const punctuation = {Equal: '=', Minus: '-', Comma: ',', Period: '.', Slash: '/', Semicolon: ';', Quote: "'", BracketLeft: '[', BracketRight: ']'};
            if (punctuation[event.code]) key = punctuation[event.code];
            else if (/^Digit[0-9]$/.test(event.code)) key = event.code.slice(-1);
        }
        if (key?.length === 1) key = key.toUpperCase();
        return ((event.ctrlKey || event.metaKey) ? 'Ctrl+' : '') + (event.altKey ? 'Alt+' : '') + (event.shiftKey ? 'Shift+' : '') + key;
    };
    Object.defineProperty(window, 'CFSKeybinds', {value: Object.freeze({
        get: (context, action) => bindings[context]?.[action] || '',
        matches: (context, action, event) => !event.isComposing && !!bindings[context]?.[action] && bindings[context][action] === chord(event)
    })});
    document.addEventListener('manual-editor-options', event => {
        if (event.detail.keybindings) bindings = freeze(event.detail.keybindings);
    });
})();

const adminApp = document.getElementById('admin-app');
const editor = document.getElementById('markdown-editor');
const notice = document.getElementById('admin-notice');
const saveButton = document.getElementById('save-content');
let savingContent = false;
let version = adminApp.dataset.version;
let dirty = false;
let savedContent = editor.value;
let glossaryDirty = false;
let previewTimer;
let previewController;
let pendingActions = 0;

function updateSaveState() {
	const missing = !window.CFSManual.snapshot().files['Content/' + adminApp.dataset.file];
	saveButton.disabled = savingContent || !dirty || missing;
	saveButton.classList.toggle('btn-warning', dirty);
	saveButton.classList.toggle('btn-outline-light', !dirty);
	saveButton.title = savingContent ? 'Saving content…' : missing ? 'No saved source file' : dirty ? 'Save content (' + (window.CFSKeybinds.get('Manual Editor', 'Save') || 'Unassigned') + ')' : 'No unsaved content changes';
	saveButton.setAttribute('aria-label', saveButton.title);
}

function showNotice(message, error = false) {
	notice.textContent = message;
	notice.className = 'alert ' + (error ? 'alert-danger' : 'alert-success');
}

async function post(action, values = {}, signal) {
	if (signal?.aborted) throw new DOMException('Request aborted.', 'AbortError');
	let result;
	pendingActions++;
	try { result = await window.CFSManual.action(action, values); }
	finally { pendingActions--; }
	if (signal?.aborted) throw new DOMException('Request aborted.', 'AbortError');
	return result;
}

function changed(event) {
	window.CFSManualEditing?.record(event?.type === 'input');
	dirty = editor.value !== savedContent;
	updateSaveState();
	clearTimeout(previewTimer);
	previewTimer = setTimeout(preview, 650);
}

async function preview() {
	previewController?.abort();
	previewController = new AbortController();
	try {
		const result = await post('preview', { content: editor.value, file: adminApp.dataset.file }, previewController.signal);
		document.getElementById('markdown-preview').innerHTML = result.html;
	} catch (error) {
		if (error.name !== 'AbortError') showNotice(error.message, true);
	}
}

async function save() {
	updateSaveState();
	if (saveButton.disabled) return;
	savingContent = true; updateSaveState();
	const submitted = editor.value;
	try {
		const result = await post('save', { file: adminApp.dataset.file, content: submitted, version });
		version = result.version;
		savedContent = submitted;
		dirty = editor.value !== savedContent;
		updateSaveState();
		showNotice(result.message);
	} catch (error) {
		showNotice(error.message, true);
	} finally {
		savingContent = false; updateSaveState();
	}
}

editor.addEventListener('input', changed);
editor.addEventListener('keydown', event => {
    const match = action => window.CFSKeybinds.matches('Manual Editor', action, event);
    for (const [action, wrap] of Object.entries({Bold: 'bold', Italic: 'italic', Underline: 'underline', Strike: 'strike'})) {
        if (match(action)) {
            event.preventDefault();
            if (!event.repeat) document.querySelector('[data-wrap-markdown="' + wrap + '"]').click();
            return;
        }
    }
    if (match('Save')) { event.preventDefault(); save(); }
});
document.getElementById('save-content').addEventListener('click', save);
document.getElementById('preview-content').addEventListener('click', preview);
window.addEventListener('beforeunload', event => {
	if (dirty || glossaryDirty || window.CFSManual.hasSettingsDrafts()) { event.preventDefault(); event.returnValue = ''; }
});
document.getElementById('content-file').addEventListener('change', event => {
	window.CFSManual.open(event.target.value);
});
// Adjacent-file navigation uses the dropdown's existing unsaved-change handling.
const contentFile = document.getElementById('content-file');
const previousContent = document.getElementById('previous-content');
const nextContent = document.getElementById('next-content');
function updateContentNavigation() {
	previousContent.disabled = contentFile.selectedIndex <= 0;
	nextContent.disabled = contentFile.selectedIndex < 0 || contentFile.selectedIndex >= contentFile.options.length - 1;
}
for (const [button, step] of [[previousContent, -1], [nextContent, 1]]) {
	button.addEventListener('click', () => {
		const index = contentFile.selectedIndex + step;
		if (index < 0 || index >= contentFile.options.length) return;
		contentFile.selectedIndex = index;
		contentFile.dispatchEvent(new Event('change'));
	});
}
contentFile.addEventListener('change', updateContentNavigation);
updateContentNavigation();
// Additional ranges are tag targets; native typing edits only the active range.
const selectionHighlights = document.getElementById('markdown-selections');
const selectionStatus = document.getElementById('selection-status');
let editorSelections = [];
let selectionBase = [];
let selectingWithPointer = false;
let activeSelection = '';

function selectionKey() {
	return editor.selectionStart + ':' + editor.selectionEnd;
}

function mergeEditorSelections(ranges) {
	const sorted = ranges.filter(range => range.end > range.start)
		.map(range => ({ start: range.start, end: range.end }))
		.sort((a, b) => a.start - b.start || a.end - b.end);
	const merged = [];
	sorted.forEach(range => {
		const previous = merged[merged.length - 1];
		if (previous && range.start < previous.end) previous.end = Math.max(previous.end, range.end);
		else merged.push(range);
	});
	return merged;
}

function drawEditorSelections() {
	const fragment = document.createDocumentFragment();
	let position = 0;
	editorSelections.forEach(range => {
		fragment.append(document.createTextNode(editor.value.slice(position, range.start)));
		const mark = document.createElement('mark');
		mark.textContent = editor.value.slice(range.start, range.end);
		fragment.append(mark);
		position = range.end;
	});
	fragment.append(document.createTextNode(editor.value.slice(position) + '\n'));
	selectionHighlights.replaceChildren(fragment);
	selectionHighlights.style.width = editor.clientWidth + 'px';
	selectionHighlights.style.height = editor.clientHeight + 'px';
	selectionHighlights.scrollTop = editor.scrollTop;
	selectionHighlights.scrollLeft = editor.scrollLeft;
	selectionStatus.textContent = editorSelections.length > 1 ? editorSelections.length + ' selections' : '';
}

function captureEditorSelection(base = [], trim = false) {
	const start = editor.selectionStart;
	let end = editor.selectionEnd;
	const direction = editor.selectionDirection;
	if (trim && start < end) {
		while (end > start && /[ \t]/.test(editor.value[end - 1])) end--;
		if (end === start) end = editor.selectionEnd;
		if (end !== editor.selectionEnd) editor.setSelectionRange(start, end, direction);
	}
	editorSelections = mergeEditorSelections([...base, { start, end }]);
	activeSelection = selectionKey();
	drawEditorSelections();
}

editor.addEventListener('pointerdown', event => {
	if (event.button !== 0) return;
	if (selectionKey() !== activeSelection) captureEditorSelection();
	selectionBase = event.ctrlKey || event.metaKey ? editorSelections.slice() : [];
	selectingWithPointer = true;
	editorSelections = selectionBase.slice();
	drawEditorSelections();
});
document.addEventListener('pointerup', () => {
	if (!selectingWithPointer) return;
	selectingWithPointer = false;
	captureEditorSelection(selectionBase, true);
});
document.addEventListener('pointercancel', () => {
	if (!selectingWithPointer) return;
	selectingWithPointer = false;
	captureEditorSelection();
});
editor.addEventListener('dblclick', () => captureEditorSelection(selectionBase, true));
editor.addEventListener('keyup', event => {
	if (['Control', 'Meta', 'Shift', 'Alt'].includes(event.key)) return;
	if (selectionKey() !== activeSelection || event.key === 'Escape') captureEditorSelection();
});
editor.addEventListener('input', () => {
	selectionBase = [];
	captureEditorSelection();
});
editor.addEventListener('scroll', () => {
	selectionHighlights.scrollTop = editor.scrollTop;
	selectionHighlights.scrollLeft = editor.scrollLeft;
});
new ResizeObserver(drawEditorSelections).observe(editor);

// Delegation keeps saved favorite references on the same selection/wrapping path.
document.addEventListener('mousedown', event => {
	const button = event.target.closest('[data-wrap-style], [data-wrap-markdown]');
	if (!button) return;
	if (button.draggable && button.closest('.tag-grid, #favorite-tags')) {
		if (selectionKey() !== activeSelection) captureEditorSelection();
	} else event.preventDefault();
});
document.addEventListener('click', event => {
		const button = event.target.closest('[data-wrap-style], [data-wrap-markdown]');
		if (!button) return;
		if (selectionKey() !== activeSelection) captureEditorSelection();
		const style = button.dataset.wrapStyle;
		const delimiters = {bold: ['**', '**'], italic: ['*', '*'], underline: ['<u>', '</u>'], code: ['`', '`'], strike: ['~~', '~~'], heading: ['## ', ''], bullet: ['- ', ''], quote: ['> ', '']};
		const pair = delimiters[button.dataset.wrapMarkdown];
		if (!style && !pair) return;
		const prefix = !button.hasAttribute('data-glossary-tag') && ['sup', 'g', 'u'].includes(style?.toLowerCase()) ? ':' : '';
		const open = style ? '<' + prefix + style + '>' : pair[0];
		const close = style ? '</' + prefix + style + '>' : pair[1];
		const ranges = mergeEditorSelections(editorSelections.map(range => {
			let { start, end } = range;
			while (start < end && /\s/.test(editor.value[start])) start++;
			while (end > start && /\s/.test(editor.value[end - 1])) end--;
			return { start, end };
		}));
		// Keep empty-caret insertion, but leave whitespace-only selections alone.
		if (!ranges.length && editor.selectionStart !== editor.selectionEnd) return;
		if (!ranges.length) ranges.push({ start: editor.selectionStart, end: editor.selectionEnd });
		const original = editor.value;
		const updatedSelections = [];
		let offset = 0;
		ranges.forEach(range => {
			updatedSelections.push({ start: range.start + offset + open.length, end: range.end + offset + open.length });
			offset += open.length + close.length;
		});
		// One replacement preserves all gaps and prevents shifting later targets.
		const first = ranges[0].start;
		const last = ranges[ranges.length - 1].end;
		let replacement = '';
		let position = first;
		ranges.forEach(range => {
			replacement += original.slice(position, range.start) + open + original.slice(range.start, range.end) + close;
			position = range.end;
		});
		window.CFSManualEditing?.before();
		editor.setRangeText(replacement, first, last, 'end');
		editor.focus({ preventScroll: true });
		const active = updatedSelections[updatedSelections.length - 1];
		editor.setSelectionRange(active.start, active.end);
		editorSelections = updatedSelections.filter(range => range.end > range.start);
		activeSelection = selectionKey();
		selectionBase = [];
		drawEditorSelections();
		changed();
});
// Compare the actual styled text against both reference-button surfaces.
function updateStylePreviewBackgrounds() {
	const dark = [16, 23, 29];
	const light = [230, 227, 218];
	function luminance(channels) {
		const linear = channels.map(channel => {
			const value = channel / 255;
			return value <= .04045 ? value / 12.92 : ((value + .055) / 1.055) ** 2.4;
		});
		return linear[0] * .2126 + linear[1] * .7152 + linear[2] * .0722;
	}
	document.querySelectorAll('.tag-grid [data-wrap-style]').forEach(button => {
		const label = button.querySelector('[data-inline]');
		if (!label) return;
		const values = getComputedStyle(label).color.match(/[\d.]+/g)?.map(Number);
		if (!values || values.length < 3) return;
		const alpha = values[3] ?? 1;
		function contrast(background) {
			const text = luminance(values.slice(0, 3).map((channel, index) => channel * alpha + background[index] * (1 - alpha)));
			const surface = luminance(background);
			return (Math.max(text, surface) + .05) / (Math.min(text, surface) + .05);
		}
		const useLight = contrast(light) > contrast(dark);
		button.classList.toggle('style-preview-light', useLight);
		button.classList.toggle('style-preview-dark', !useLight);
	});
}
updateStylePreviewBackgrounds();

document.getElementById('tag-search').addEventListener('input', event => {
	const search = event.target.value.toLowerCase();
	document.querySelectorAll('.tag-grid [data-wrap-style]').forEach(button => {
		button.hidden = !button.dataset.wrapStyle.toLowerCase().includes(search);
	});
});

function element(tag, text, className) {
	const node = document.createElement(tag);
	if (text !== undefined) node.textContent = text;
	if (className) node.className = className;
	return node;
}

const documentOrderList = document.getElementById('document-order-list');
let documentOrderState = JSON.parse(document.getElementById('document-order-data').textContent);
let draggedDocument = null;
let savingDocumentOrder = false;
if (location.hash === '#document-order-tab') bootstrap.Tab.getOrCreateInstance(document.querySelector('[data-bs-target="#document-order-tab"]')).show();
function canChangeDocumentOrder() {
	if (dirty || glossaryDirty) { showNotice('Save your drafts before changing document order.', true); return false; }
	return !savingDocumentOrder;
}
async function saveDocumentOrder() {
	if (savingDocumentOrder) return;
	const names = Array.from(documentOrderList.children).map(item => item.dataset.document);
	if (JSON.stringify(names) === JSON.stringify(documentOrderState.names)) return;
	savingDocumentOrder = true; documentOrderList.classList.add('is-saving');
	document.getElementById('document-order-status').textContent = 'Saving…';
	try {
		await post('order-save', { names: JSON.stringify(names), version: documentOrderState.version });
		location.hash = 'document-order-tab'; location.reload();
	} catch (error) {
		showNotice(error.message, true);
		documentOrderState.names.forEach(name => documentOrderList.append(Array.from(documentOrderList.children).find(item => item.dataset.document === name)));
		document.getElementById('document-order-status').textContent = 'Order not saved';
		savingDocumentOrder = false; documentOrderList.classList.remove('is-saving');
	}
}
documentOrderList.addEventListener('dragstart', event => {
	if (!canChangeDocumentOrder()) { event.preventDefault(); return; }
	draggedDocument = event.target.closest('li[data-document]');
	if (!draggedDocument) return;
	draggedDocument.classList.add('is-dragging'); event.dataTransfer.effectAllowed = 'move';
	event.dataTransfer.setData('text/plain', draggedDocument.dataset.document);
});
documentOrderList.addEventListener('dragover', event => {
	if (!draggedDocument) return;
	event.preventDefault();
	const target = event.target.closest('li[data-document]');
	if (!target || target === draggedDocument) return;
	const box = target.getBoundingClientRect();
	documentOrderList.insertBefore(draggedDocument, event.clientY > box.top + box.height / 2 ? target.nextSibling : target);
});
documentOrderList.addEventListener('drop', event => {
	if (!draggedDocument) return;
	event.preventDefault(); draggedDocument.classList.remove('is-dragging'); draggedDocument = null;
	saveDocumentOrder();
});
documentOrderList.addEventListener('dragend', () => {
	if (!draggedDocument) return;
	draggedDocument.classList.remove('is-dragging'); draggedDocument = null;
	documentOrderState.names.forEach(name => documentOrderList.append(Array.from(documentOrderList.children).find(item => item.dataset.document === name)));
});
documentOrderList.addEventListener('click', event => {
	const button = event.target.closest('[data-order-up], [data-order-down]');
	if (!button || !canChangeDocumentOrder()) return;
	const item = button.closest('li');
	if (button.hasAttribute('data-order-up') && item.previousElementSibling) documentOrderList.insertBefore(item, item.previousElementSibling);
	if (button.hasAttribute('data-order-down') && item.nextElementSibling) documentOrderList.insertBefore(item.nextElementSibling, item);
	saveDocumentOrder();
});

// Glossary page content and alternatives share their existing source files.
let glossaryState = JSON.parse(document.getElementById('glossary-data').textContent);
const glossaryForm = document.getElementById('glossary-form');
const glossaryEntry = document.getElementById('glossary-entry');
const glossaryAlternatives = document.getElementById('glossary-alternatives');
const glossaryDelay = document.getElementById('glossary-delay');
const glossarySeparator = document.getElementById('glossary-separator');
const glossaryAutoLink = document.getElementById('glossary-auto-link');
const glossarySaveStatus = document.getElementById('glossary-save-status');
const glossaryDocument = document.getElementById('glossary-document');
const glossaryDocumentPreview = document.getElementById('glossary-document-preview');
const glossaryDocumentStatus = document.getElementById('glossary-document-status');
const glossaryTitle = document.getElementById('glossary-definition-title');
let glossaryDocumentVersion = '';
let glossaryDocumentBaseline = '';
let glossaryTitleBaseline = '';
let glossaryDelaySaving = false;
let glossarySeparatorBaseline = glossaryState.alias_separator;
glossarySeparator.value = glossarySeparatorBaseline;
let glossaryDelayBaseline = String(glossaryState.hover_delay_ms);
let glossaryAutoLinkBaseline = glossaryState.auto_link_terms === true;
glossaryDelay.value = glossaryDelayBaseline;
glossaryAutoLink.checked = glossaryAutoLinkBaseline;
let glossaryPreviewTimer;
let glossaryPreviewController;
let glossaryHasPreview = false;
let glossarySelected = null;
let glossaryBaseline = '';
function applyGlossarySource(result) {
	glossaryDocumentVersion = result.version;
	if (adminApp.dataset.file === result.glossary.document.file && !dirty) {
		editor.value = result.source_content; savedContent = editor.value; version = result.version;
		captureEditorSelection(); window.CFSManualEditing?.reset(); updateSaveState();
	}
}
function glossaryFingerprint() {
	return JSON.stringify([glossaryAlternatives.value]);
}
function updateGlossaryDirty() {
	glossaryDirty = glossaryFingerprint() !== glossaryBaseline || glossaryDocument.value !== glossaryDocumentBaseline || glossaryTitle.value !== glossaryTitleBaseline || glossaryDelayChanged();
	document.getElementById('save-glossary-delay').disabled = glossaryDelaySaving || !glossaryDelayChanged();
}
function glossaryDelayChanged() { return glossarySeparator.value !== glossarySeparatorBaseline || glossaryDelay.value === '' || Number(glossaryDelay.value) !== Number(glossaryDelayBaseline) || glossaryAutoLink.checked !== glossaryAutoLinkBaseline; }
function loadGlossaryEntry(id, preserveContent = false) {
	glossarySelected = id;
	glossaryEntry.value = id || '';
	glossaryAlternatives.value = (glossaryState.alternatives[id] || []).join('\n');
	if (!preserveContent) {
		glossaryTitle.value = glossaryState.entries[id]?.title || '';
		glossaryTitleBaseline = glossaryTitle.value;
		glossaryDocument.value = glossaryState.entries[id]?.markdown || '';
		glossaryDocumentBaseline = glossaryDocument.value;
		glossaryDocumentVersion = glossaryState.entries[id]?.version || glossaryState.document.version;
		glossaryDocumentStatus.textContent = 'Saved';
		glossaryHasPreview = false;
		previewGlossaryDocument();
	}
	document.getElementById('save-glossary').disabled = !id;
	document.getElementById('save-glossary-document').disabled = !id;
	document.getElementById('glossary-delete').disabled = !id;
	glossaryBaseline = glossaryFingerprint();
	updateGlossaryDirty();
	glossarySaveStatus.textContent = 'Saved';
}
Object.entries(glossaryState.entries).forEach(([id, entry]) => {
	const option = element('option', entry.title);
	option.value = id;
	glossaryEntry.append(option);
});
loadGlossaryEntry(Object.keys(glossaryState.entries)[0] || null);
glossaryEntry.addEventListener('change', () => {
	if ((glossaryFingerprint() !== glossaryBaseline || glossaryDocument.value !== glossaryDocumentBaseline || glossaryTitle.value !== glossaryTitleBaseline) && !confirm('Discard the unsaved changes for this entry?')) { glossaryEntry.value = glossarySelected; return; }
	loadGlossaryEntry(glossaryEntry.value);
});
glossaryForm.addEventListener('input', event => {
	if (event.target === glossaryEntry) return;
	updateGlossaryDirty();
	glossarySaveStatus.textContent = glossaryFingerprint() !== glossaryBaseline ? 'Unsaved changes' : 'Saved';
});
glossaryForm.addEventListener('submit', async event => {
	event.preventDefault();
	if (!glossaryForm.reportValidity() || !glossarySelected) return;
	if (dirty && adminApp.dataset.file === glossaryState.document.file) { showNotice('Save the glossary source draft before editing aliases here.', true); return; }
	const selected = glossarySelected;
	const submitted = glossaryFingerprint();
	const button = document.getElementById('save-glossary');
	button.disabled = true;
	glossaryEntry.disabled = true;
	try {
		const result = await post('glossary-save', {entry: selected, alternatives: glossaryAlternatives.value, hover_delay_ms: glossaryState.hover_delay_ms, version: glossaryState.version});
		glossaryState = result.glossary;
		applyGlossarySource(result);
		if (submitted === glossaryFingerprint()) loadGlossaryEntry(selected, true);
		else { glossaryBaseline = submitted; updateGlossaryDirty(); glossarySaveStatus.textContent = 'Unsaved changes'; }
		document.querySelectorAll('[data-glossary-delay]').forEach(link => { link.dataset.glossaryDelay = glossaryState.hover_delay_ms; });
		showNotice(result.message);
		await Promise.all([preview(), previewGlossaryDocument()]);
	} catch (error) { showNotice(error.message, true); }
	finally { button.disabled = false; glossaryEntry.disabled = false; }
});
async function previewGlossaryDocument() {
	glossaryPreviewController?.abort();
	glossaryPreviewController = new AbortController();
	try {
		const result = await post('preview', {content: glossaryDocument.value, glossary_entry: glossarySelected}, glossaryPreviewController.signal);
		glossaryDocumentPreview.innerHTML = result.html;
		glossaryHasPreview = true;
	} catch (error) { if (error.name !== 'AbortError') showNotice(error.message, true); }
}
function glossaryDocumentChanged() {
	updateGlossaryDirty();
	glossaryDocumentStatus.textContent = glossaryDocument.value !== glossaryDocumentBaseline || glossaryTitle.value !== glossaryTitleBaseline ? 'Unsaved changes' : 'Saved';
	clearTimeout(glossaryPreviewTimer);
	glossaryPreviewTimer = setTimeout(previewGlossaryDocument, 650);
}
glossaryDocument.addEventListener('input', glossaryDocumentChanged);
glossaryTitle.addEventListener('input', glossaryDocumentChanged);
document.getElementById('preview-glossary-document').addEventListener('click', previewGlossaryDocument);
async function saveGlossaryDocument() {
	if (!glossaryTitle.reportValidity()) return;
	if (glossaryFingerprint() !== glossaryBaseline) { showNotice('Save your alternative strings before saving the definition.', true); return; }
	if (dirty && adminApp.dataset.file === glossaryState.document.file) { showNotice('Save the glossary draft in Content Editor first, so the two editors cannot overwrite each other.', true); return; }
	const button = document.getElementById('save-glossary-document');
	const submitted = glossaryDocument.value;
	const submittedTitle = glossaryTitle.value;
	const selected = glossarySelected;
	button.disabled = true;
	glossaryEntry.disabled = true;
	glossaryAlternatives.disabled = true;
	try {
		const result = await post('glossary-content-save', {entry: selected || '', title: submittedTitle, content: submitted, version: glossaryDocumentVersion});
		glossaryDocumentVersion = result.version;
		glossaryDocumentBaseline = submitted;
		glossaryTitleBaseline = submittedTitle;
		glossaryState = result.glossary;
		applyGlossarySource(result);
		glossaryEntry.replaceChildren();
		Object.entries(glossaryState.entries).forEach(([id, entry]) => { const option = element('option', entry.title); option.value = id; glossaryEntry.append(option); });
		loadGlossaryEntry(result.entry_id, true);
		glossaryDocumentStatus.textContent = glossaryDocument.value !== submitted || glossaryTitle.value !== submittedTitle ? 'Unsaved changes' : 'Saved';
		if (adminApp.dataset.file === glossaryState.document.file && !dirty) {
			editor.value = result.source_content; savedContent = editor.value; version = result.version; captureEditorSelection(); window.CFSManualEditing?.reset();
			await preview();
		}
		showNotice(result.message);
		await previewGlossaryDocument();
	} catch (error) { showNotice(error.message, true); }
	finally { button.disabled = false; glossaryEntry.disabled = false; glossaryAlternatives.disabled = false; }
}
document.getElementById('save-glossary-document').addEventListener('click', saveGlossaryDocument);
glossaryDocument.addEventListener('keydown', event => {
	if (window.CFSKeybinds.matches('Manual Glossary', 'Save', event)) { event.preventDefault(); saveGlossaryDocument(); }
});
document.getElementById('glossary-apply-style').addEventListener('click', () => {
	let start = glossaryDocument.selectionStart; let end = glossaryDocument.selectionEnd;
	while (start < end && /\s/.test(glossaryDocument.value[start])) start++;
	while (end > start && /\s/.test(glossaryDocument.value[end - 1])) end--;
	const style = document.getElementById('glossary-document-style').value;
	const prefix = ['sup', 'g'].includes(style.toLowerCase()) ? ':' : '';
	const open = '<' + prefix + style + '>';
	const selected = glossaryDocument.value.slice(start, end);
	glossaryDocument.setRangeText(open + selected + '</' + prefix + style + '>', start, end, 'end');
	glossaryDocument.focus(); glossaryDocument.setSelectionRange(start + open.length, start + open.length + selected.length);
	glossaryDocumentChanged();
});
document.getElementById('glossary-insert-image').addEventListener('click', () => {
	const source = prompt('Image address or path relative to the website (for example, images/example.png):');
	if (!source?.trim()) return;
	const description = prompt('Image description:', '') ?? '';
	const path = source.trim().replace(/\s/g, encodeURIComponent).replace(/\(/g, '%28').replace(/\)/g, '%29');
	glossaryDocument.setRangeText('![' + description.replace(/\]/g, '\\]') + '](' + path + ')', glossaryDocument.selectionStart, glossaryDocument.selectionEnd, 'end');
	glossaryDocument.focus(); glossaryDocumentChanged();
});
document.querySelector('[data-bs-target="#glossary-tab"]').addEventListener('shown.bs.tab', () => { if (!glossaryHasPreview) previewGlossaryDocument(); });
document.getElementById('glossary-filter').addEventListener('input', event => {
	const query = event.target.value.toLocaleLowerCase();
	Array.from(glossaryEntry.options).forEach(option => { option.hidden = option.value !== glossarySelected && !option.textContent.toLocaleLowerCase().includes(query); });
});
document.getElementById('glossary-global-form').addEventListener('input', () => {
	updateGlossaryDirty();
	document.getElementById('glossary-global-status').textContent = glossaryDelayChanged() ? 'Unsaved changes' : 'Saved';
});
document.getElementById('glossary-global-form').addEventListener('submit', async event => {
	event.preventDefault();
	if (!glossaryDelayChanged()) return;
	if (dirty && adminApp.dataset.file === glossaryState.document.file) { showNotice('Save the glossary source draft before editing settings here.', true); return; }
	const button = document.getElementById('save-glossary-delay');
	const submitted = glossaryDelay.value;
	const submittedAutoLink = glossaryAutoLink.checked;
	const submittedSeparator = glossarySeparator.value;
	glossaryDelaySaving = true;
	button.disabled = true;
	try {
		const result = await post('glossary-delay-save', {hover_delay_ms: submitted, auto_link_terms: submittedAutoLink, alias_separator: submittedSeparator, version: glossaryState.version});
		glossaryState = result.glossary;
		applyGlossarySource(result);
		glossarySeparatorBaseline = glossaryState.alias_separator;
		if (glossarySeparator.value === submittedSeparator) glossarySeparator.value = glossarySeparatorBaseline;
		if (glossaryDelay.value === submitted) glossaryDelay.value = String(glossaryState.hover_delay_ms);
		glossaryDelayBaseline = String(glossaryState.hover_delay_ms);
		glossaryAutoLinkBaseline = glossaryState.auto_link_terms === true;
		updateGlossaryDirty();
		document.getElementById('glossary-global-status').textContent = glossaryDelayChanged() ? 'Unsaved changes' : 'Saved';
		document.querySelectorAll('[data-glossary-delay]').forEach(link => { link.dataset.glossaryDelay = glossaryState.hover_delay_ms; });
		showNotice(result.message);
		await Promise.all([preview(), previewGlossaryDocument()]);
	} catch (error) { showNotice(error.message, true); }
	finally { glossaryDelaySaving = false; updateGlossaryDirty(); }
});
document.getElementById('glossary-new').addEventListener('click', () => {
	if ((glossaryFingerprint() !== glossaryBaseline || glossaryDocument.value !== glossaryDocumentBaseline || glossaryTitle.value !== glossaryTitleBaseline) && !confirm('Discard this entry draft and create a new entry?')) return;
	Array.from(glossaryEntry.options).filter(option => option.value === '').forEach(option => option.remove());
	const option = element('option', 'New entry'); option.value = ''; glossaryEntry.append(option);
	loadGlossaryEntry('');
	document.getElementById('save-glossary-document').disabled = false;
	glossaryTitle.focus();
});
document.getElementById('glossary-delete').addEventListener('click', async () => {
	if (!glossarySelected) return;
	if (dirty && adminApp.dataset.file === glossaryState.document.file) { showNotice('Save the glossary draft in Content Editor before deleting entries.', true); return; }
	if (!confirm('Delete “' + glossaryState.entries[glossarySelected].title + '” and its alternatives? Text using this entry will keep its style but lose its glossary link. Unsaved entry changes will be discarded.')) return;
	const button = document.getElementById('glossary-delete'); button.disabled = true;
	glossaryEntry.disabled = true;
	try {
		const result = await post('glossary-delete', {entry: glossarySelected, version: glossaryDocumentVersion, settings_version: glossaryState.version});
		glossaryState = result.glossary;
		applyGlossarySource(result);
		glossaryEntry.replaceChildren();
		Object.entries(glossaryState.entries).forEach(([id, entry]) => { const option = element('option', entry.title); option.value = id; glossaryEntry.append(option); });
		loadGlossaryEntry(Object.keys(glossaryState.entries)[0] || null);
		if (adminApp.dataset.file === glossaryState.document.file && !dirty) { editor.value = result.source_content; savedContent = editor.value; version = result.version; captureEditorSelection(); window.CFSManualEditing?.reset(); await preview(); }
		showNotice('Glossary entry deleted. Previous content and alternatives were backed up.');
	} catch (error) { showNotice(error.message, true); }
	finally { button.disabled = !glossarySelected; glossaryEntry.disabled = false; }
});
document.querySelectorAll('[data-glossary-help]').forEach(button => bootstrap.Popover.getOrCreateInstance(button, {trigger: 'hover focus', container: 'body'}));
if (location.hash === '#glossary-tab') bootstrap.Tab.getOrCreateInstance(document.querySelector('[data-bs-target="#glossary-tab"]')).show();

// Native close protection observes the same draft flags as the original page.
window.CFSManual.bindDirty(() => dirty || glossaryDirty);
window.CFSManual.reportDirty();
updateSaveState();

// Apply saved source changes in place. Draft baselines remain unchanged so
// the existing version checks reject stale saves instead of overwriting disk.
window.CFSManual.bindOpenGuard(discardApproved => {
	if (!discardApproved && (dirty || glossaryDirty) && !confirm('Leave this file without saving your changes?')) {
		contentFile.value = adminApp.dataset.file; return null;
	}
	const fingerprint = () => JSON.stringify([editor.value, glossaryDocument.value, glossaryTitle.value, glossaryAlternatives.value, glossaryDelay.value, glossaryAutoLink.checked, glossarySeparator.value]);
	const before = fingerprint();
	return () => fingerprint() === before;
});
window.CFSManual.bindLive((previous, snapshot, state) => {
	if (Object.hasOwn(state, 'openFile')) {
		clearTimeout(previewTimer); previewController?.abort();
		const source = snapshot.files['Content/' + state.openFile];
		editor.value = source?.text || ''; savedContent = editor.value; version = source?.version || '';
		dirty = false; glossaryDirty = false; adminApp.dataset.file = state.openFile;
		editor.setSelectionRange(0, 0); editor.scrollTop = 0; editor.scrollLeft = 0;
		editorSelections = []; selectionBase = []; captureEditorSelection(); window.CFSManualEditing?.reset();
		showNotice('Opened ' + (state.openFile || 'an empty manual') + '.');
	}
	const selected = adminApp.dataset.file;
	const current = snapshot.files['Content/' + selected];
	const files = Object.keys(snapshot.files).filter(path => /^Content\/[^/]+\.md$/i.test(path));
	let next = selected;
	if (!dirty && !current) next = files.find(path => path.slice(8, -3) === state.order.names[0])?.slice(8) || '';
	const source = snapshot.files['Content/' + next];
	if (!dirty && (next !== selected || source?.text !== savedContent)) {
		const start = editor.selectionStart, end = editor.selectionEnd, top = editor.scrollTop;
		editor.value = source?.text || ''; savedContent = editor.value;
		editor.setSelectionRange(Math.min(start, editor.value.length), Math.min(end, editor.value.length));
		editor.scrollTop = top;
		captureEditorSelection(); window.CFSManualEditing?.reset();
	}
	if (!dirty) { version = source?.version || ''; adminApp.dataset.file = next; adminApp.dataset.version = version; }
	else if (!current || current.version !== version) {
		showNotice('The current file ' + (current ? 'changed externally.' : 'was deleted externally.') + ' Your draft is preserved. Copy it before leaving this page, or restore the file externally; saving cannot overwrite the changed source.', true);
	}
	contentFile.replaceChildren();
	for (const [index, stem] of state.order.names.entries()) {
		const path = files.find(path => path.slice(8, -3) === stem);
		if (!path) continue;
		const option = element('option', (index + 1) + '. ' + stem); option.value = path.slice(8); contentFile.append(option);
	}
	if (dirty && !current) { const option = element('option', selected + ' [missing]'); option.value = selected; contentFile.append(option); }
	contentFile.value = next; updateContentNavigation();
	for (const id of ['rename-content', 'delete-content']) document.getElementById(id).disabled = !source;
	updateSaveState();
	documentOrderState = state.order; documentOrderList.replaceChildren();
	for (const [index, name] of state.order.names.entries()) {
		const item = element('li'); item.draggable = true; item.dataset.document = name;
		item.append(element('span', index + 1, 'document-position'), element('span', name, 'document-name'));
		for (const [direction, text] of [['up', '↑'], ['down', '↓']]) {
			const button = element('button', text, 'btn btn-sm btn-outline-light'); button.type = 'button'; button.setAttribute('data-order-' + direction, ''); button.setAttribute('aria-label', 'Move ' + name + ' ' + direction); item.append(button);
		}
		documentOrderList.append(item);
	}
	if (!glossaryDirty) {
		const selection = glossarySelected;
		glossaryState = state.glossary;
		glossarySeparatorBaseline = glossaryState.alias_separator; glossarySeparator.value = glossarySeparatorBaseline;
		glossaryDelayBaseline = String(glossaryState.hover_delay_ms); glossaryDelay.value = glossaryDelayBaseline;
		glossaryAutoLinkBaseline = glossaryState.auto_link_terms === true; glossaryAutoLink.checked = glossaryAutoLinkBaseline;
		glossaryEntry.replaceChildren();
		Object.entries(glossaryState.entries).forEach(([id, entry]) => { const option = element('option', entry.title); option.value = id; glossaryEntry.append(option); });
		loadGlossaryEntry(glossaryState.entries[selection] ? selection : Object.keys(glossaryState.entries)[0] || null);
	} else if (state.glossary.document.version !== glossaryState.document.version || state.glossary.version !== glossaryState.version) {
		showNotice('Glossary sources changed externally. Your glossary draft is preserved; save conflicts will be reported.', true);
	}
	const fontStyle = document.getElementById('game-font-styles');
	const fontCSS = (snapshot.files['Styles/font-styles.css']?.text || '').replace(/@font-face\s*\{[^{}]*\}/g, '');
	if (fontStyle.textContent !== fontCSS) fontStyle.textContent = fontCSS;
	const appearanceStyle = document.getElementById('manual-appearance-styles');
	if (appearanceStyle.textContent !== (snapshot.appearanceCSS || '')) appearanceStyle.textContent = snapshot.appearanceCSS || '';
	preview(); window.CFSManual.reportDirty();
	if (snapshot.glossaryError) showNotice(snapshot.glossaryError, true);
}, () => pendingActions === 0 && !savingDocumentOrder && !draggedDocument && !glossaryDelaySaving);

// Insert defaults into the source draft, never silently save or overwrite it.
document.getElementById('insert-glossary-settings').addEventListener('click', async () => {
	const api = window.CFSManual;
	try {
		const file = glossaryState.document.file;
		if (adminApp.dataset.file !== file) await api.open(file);
		if (adminApp.dataset.file !== file) return;
		const text = editor.value;
		const result = await api.request({action: 'glossary-parse', content: text});
		if (adminApp.dataset.file !== file || editor.value !== text) { showNotice('The source draft changed. Click Insert Glossary Settings again.', true); return; }
		bootstrap.Tab.getOrCreateInstance(document.querySelector('[data-bs-target="#editor-tab"]')).show();
		const line = result.glossary.settingsStart;
		if (line) {
			const lines = text.split(/\r?\n/);
			const newline = text.includes('\r\n') ? '\r\n' : '\n';
			const start = lines.slice(0, line - 1).join(newline).length + (line > 1 ? newline.length : 0);
			editor.focus(); editor.setSelectionRange(start, start + lines[line - 1].length);
		} else {
			window.CFSManualEditing?.before();
			const block = api.snapshot().glossaryTemplate + '\n\n';
			editor.setRangeText(block, 0, 0, 'select'); editor.focus();
			editor.dispatchEvent(new Event('input', {bubbles: true}));
		}
	} catch (error) { showNotice(error.message, true); }
});
if (window.CFSManual.snapshot().glossaryError) showNotice(window.CFSManual.snapshot().glossaryError, true);
