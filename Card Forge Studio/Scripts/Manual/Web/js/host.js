'use strict';
/* The original admin owns the interface. This module supplies Studio transport,
   game data, and the processing formerly performed by its PHP endpoints. */
(() => {
	let snapshot = JSON.parse(document.getElementById('studio-bootstrap').textContent);
	let nextId = 1;
	let active = null;
	let transportReady = document.readyState === 'complete';
	const queue = [];
	const md = window.markdownit({html: false, linkify: false, breaks: false});
	window.CFSManualContainers.installImages(md, () => snapshot.imageCatalog);
	const validateLink = md.validateLink;
	// Only this exact, attribute-restricted anchor syntax creates an HTML target.
	// Markdown's code rules run first, so examples inside code remain literal.
	md.inline.ruler.before('html_inline', 'manual_anchor', (state, silent) => {
		const match = /^<a id="([A-Za-z][A-Za-z0-9_-]*)"><\/a>/.exec(state.src.slice(state.pos));
		if (!match) return false;
		if (!silent) { const token = state.push('html_inline', '', 0); token.content = '<a class="manual-anchor" id="' + match[1] + '"></a>'; }
		state.pos += match[0].length;
		return true;
	});
	md.validateLink = url => !/^cfsmanual:/i.test(url) && validateLink(url);
	md.renderer.rules.heading_open = (tokens, index, options, environment, renderer) => {
		const id = environment.headingIds?.get(tokens[index].map?.[0]);
		if (id) tokens[index].attrSet('id', id);
		return renderer.renderToken(tokens, index, options);
	};
	let dirtyReader = () => false;
	const settingsDrafts = new Set();
	let liveRevision = 0, appliedRevision = 0, liveTimer = null, liveReading = false;
	let liveHandler = null, liveReady = () => false, liveError = '';
	let openingFile = false, prepareOpen = null;
	let assetRevision = 0;
	function freshAsset(value) {
		const base = snapshot.context.manualURL.replace(/\/$/, '') + '/Images/';
		if (!assetRevision || !value.startsWith(base)) return value;
		const url = new URL(value); url.searchParams.set('cfs-source', assetRevision); return url.href;
	}
	function invalidate(revision) {
		liveRevision = Math.max(liveRevision, revision);
		if (!liveTimer && liveRevision > appliedRevision) liveTimer = setTimeout(refreshLive, 200);
	}
	async function refreshLive() {
		liveTimer = null;
		if (liveReading) return;
		if (!transportReady || active || queue.length || openingFile || settingsDrafts.size || !liveHandler || !liveReady()) { invalidate(liveRevision); return; }
		liveReading = true;
		try {
			const result = await request({action: 'live-snapshot'});
			if (openingFile || settingsDrafts.size || !liveReady()) return;
			const previous = snapshot;
			snapshot = result.snapshot;
			let state;
			try {
				state = {order: orderState(), glossary: glossaryState(), revision: result.revision};
				const favorites = config('Config/editor-settings.json').favorites;
				if (!Array.isArray(favorites) || favorites.some(name => typeof name !== 'string')) throw new Error('Invalid manual favorites settings.');
			} catch (error) { snapshot = previous; throw error; }
			assetRevision = result.revision;
			if (snapshot.appearanceCSS) snapshot.appearanceCSS = snapshot.appearanceCSS.replace(/url\((['"]?)([^)'"\s]+)\1\)/g, (_, quote, url) => 'url(' + quote + freshAsset(url) + quote + ')');
			liveHandler(previous, snapshot, state);
			rememberPage();
			appliedRevision = result.revision; liveError = '';
			document.dispatchEvent(new CustomEvent('manual-sources-updated', {detail: state}));
		} catch (error) {
			if (liveError !== error.message) {
				liveError = error.message;
				const notice = document.getElementById('admin-notice');
				notice.textContent = 'Live update paused: ' + error.message + ' Your drafts are preserved.';
				notice.className = 'alert alert-danger';
			}
		} finally {
			liveReading = false;
			if (liveRevision > appliedRevision && !liveTimer) liveTimer = setTimeout(refreshLive, 1000);
		}
	}

	/** Escapes plain text for generated HTML and attributes. */
	function escape(value) { return String(value).replace(/[&<>"']/g, char => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[char])); }
	/** Returns a required game-owned snapshot record. */
	function record(path) { const value = snapshot.files[path]; if (!value) throw new Error('Required manual file is missing: ' + path); return value; }
	/** Queues one JSON request; only one title-message exchange is in flight at a time. */
	function request(value) {
		return new Promise((resolve, reject) => {
			const encoded = encodeURIComponent(JSON.stringify(value));
			// Chromium truncates native title updates at 4096 characters. Leave
			// ample room for the protocol header as well as the encoded payload.
			const chunks = encoded.match(/.{1,2048}/g) || [''];
			queue.push({id: nextId++, chunks, index: 0, resolve, reject, operation: value.action, kind: value.kind, retries: 0, timeout: null});
			pump();
		});
	}
	/** Starts the next queued native operation. */
	function pump() { if (transportReady && !active && queue.length) { active = queue.shift(); send(); } }
	// Keep native callbacks queued until every deferred script is initialized.
	document.addEventListener('DOMContentLoaded', () => {
		transportReady = true;
		setTimeout(pump, 0);
		pollReply();
	}, {once: true});
	/** Polls only this runtime page's native-owned response file without blocking Lua. */
	function pollReply() {
		const script = document.createElement('script');
		script.src = snapshot.context.bridgeReplyURL + '?poll=' + Date.now();
		script.onload = script.onerror = () => {
			script.remove();
			setTimeout(pollReply, active ? 25 : 100);
		};
		document.head.append(script);
	}
	/** Sends a bounded title event without navigating or unloading the editor. */
	function send() {
		const item = active;
		clearTimeout(item.timeout);
		item.timeout = setTimeout(() => {
			if (active !== item) return;
			if (item.retries < 2) { item.retries++; send(); return; }
			active = null;
			document.title = 'Manual Editor';
			item.reject(new Error('Card Forge Studio did not acknowledge ' + item.operation + ' request ' + item.id + ', chunk ' + (item.index + 1) + '/' + item.chunks.length + ' after 3 attempts. Completion is unconfirmed.'));
			pump();
		}, item.operation === 'export' && item.index === item.chunks.length - 1 ? 300000 : 15000);
		const chunk = item.chunks[item.index];
		if (item.operation === 'export' && item.index === item.chunks.length - 1) document.dispatchEvent(new CustomEvent('manual-export-phase', {detail: {kind: item.kind}}));
		document.title = 'cfsmanual://bridge/' + item.id + '/' + (item.index + 1) + '/' + item.chunks.length + '?attempt=' + item.retries + '&length=' + chunk.length + '&data=' + chunk;
	}
	/** Receives a chunk acknowledgment and schedules the next title message. */
	function ack(id, part) { if (!active || active.id !== id || part !== active.index + 1) return; clearTimeout(active.timeout); active.index++; active.retries = 0; setTimeout(send, 0); }
	/** Resolves a Lua result and advances the queue after its reply script completes. */
	function receive(id, json) {
		if (!active || active.id !== id) return;
		const item = active; active = null;
		clearTimeout(item.timeout);
		document.title = 'Manual Editor';
		try { const result = JSON.parse(json); if (!result.ok) throw new Error(result.message || 'Card Forge Studio operation failed.'); if (result.snapshot && item.operation !== 'live-snapshot') snapshot = result.snapshot;
            if (result.delta) {
                const {files, removed, ...metadata} = result.delta;
                const merged = {...snapshot.files, ...files};
                for (const path of removed || []) delete merged[path];
                snapshot = {...snapshot, ...metadata, files: merged};
            }
            item.resolve(result); }
		catch (error) { item.reject(error); }
		setTimeout(pump, 0);
	}
	/** Writes one validated batch against the snapshot versions held by Lua. */
	async function write(files) { return request({action: 'write-batch', files: Object.entries(files).map(([path, text]) => ({path, text, version: record(path).version}))}); }
	/** Reports current editor draft flags to the native close handler. */
	let lastDirty;
	let dirtyTicket = 0;
	function reportDirty() {
		const dirty = !!dirtyReader() || settingsDrafts.size > 0;
		if (dirty === lastDirty) return;
		lastDirty = dirty; const ticket = ++dirtyTicket;
		request({action: 'draft-state', dirty}).catch(() => { if (ticket === dirtyTicket) lastDirty = undefined; });
	}
	/** Includes pending or failed settings saves in Studio's close protection. */
	function setSettingsDirty(name, dirty) { if (dirty) settingsDrafts.add(name); else settingsDrafts.delete(name); reportDirty(); }
	let rememberedPage = '';
	function rememberPage() {
		const file = document.getElementById('admin-app').dataset.file;
		if (!file || file === rememberedPage || !snapshot.files['Content/' + file]) return;
		rememberedPage = file;
		request({action: 'remember-page', file}).catch(error => {
			if (rememberedPage === file) rememberedPage = '';
			console.warn('Could not remember the manual page.', error);
		});
	}

	/** Switches the document in place after obtaining current saved sources. */
	async function open(file, discardApproved = false) {
		if (openingFile || settingsDrafts.size || !liveReady()) {
			document.getElementById('content-file').value = document.getElementById('admin-app').dataset.file;
			document.getElementById('admin-notice').textContent = 'Let settings finish saving, or correct their save error, before opening another document.';
			return;
		}
		const unchanged = prepareOpen?.(discardApproved);
		if (!unchanged) return;
		openingFile = true;
		try {
			const result = await request({action: 'live-snapshot'});
			if (!unchanged() || settingsDrafts.size || !liveReady()) throw new Error('The draft changed while opening the file. Your edits are preserved; select the file again.');
			const previous = snapshot;
			snapshot = result.snapshot;
			let state;
			try {
				if (file && !snapshot.files['Content/' + file]) throw new Error('The selected file no longer exists. Your current document is unchanged.');
				state = {order: orderState(), glossary: glossaryState(), revision: result.revision, openFile: file};
			} catch (error) { snapshot = previous; throw error; }
			if (snapshot.appearanceCSS) snapshot.appearanceCSS = snapshot.appearanceCSS.replace(/url\((['"]?)([^)'"\s]+)\1\)/g, (_, quote, url) => 'url(' + quote + freshAsset(url) + quote + ')');
			liveHandler(previous, snapshot, state);
			rememberPage();
		} catch (error) {
			const notice = document.getElementById('admin-notice'); notice.textContent = error.message; notice.className = 'alert alert-danger';
		} finally {
			openingFile = false;
			document.getElementById('content-file').value = document.getElementById('admin-app').dataset.file;
		}
	}
	/** Returns a parsed JSON configuration from its current snapshot. */
	function config(path) { return JSON.parse(record(path).text); }
	/** Resolves ordered filename stems, appending existing unlisted chapters. */
	function orderState() {
		const files = Object.keys(snapshot.files).filter(path => /^Content\/[^/]+\.md$/i.test(path)).map(path => path.slice(8));
		const byStem = new Map(files.map(name => [name.slice(0,-3).toLowerCase(), name]));
		const used = new Set();
		const names = [];
		for (const line of (snapshot.files['Content/_ORDER_.txt']?.text || '').split(/\r?\n/)) { const name = byStem.get(line.trim().toLowerCase()); if (name && !used.has(name)) { names.push(name.slice(0,-3)); used.add(name); } }
		for (const name of files.sort((a,b) => a.localeCompare(b))) if (!used.has(name)) names.push(name.slice(0,-3));
		return {names, version: snapshot.files['Content/_ORDER_.txt']?.version || ''};
	}
	/** Converts safely rendered heading text to its plain glossary matching string. */
	function plain(text) { const node = document.createElement('div'); node.innerHTML = md.renderInline(text.replace(/<\/?:?[A-Za-z_][A-Za-z0-9_-]*>/g,'')); return node.textContent; }
	/** Uses the shared Lua parser's state; invalid sources remain editable. */
	function glossaryState() {
		const state = structuredClone(snapshot.glossary);
		state.entries = Object.fromEntries(Object.entries(state.entries).sort(([, left], [, right]) => left.title.localeCompare(right.title, undefined, {sensitivity: 'base', numeric: true})));
		return state;
	}
	function validateGlossary(entries, alternatives) {
		const index = new Map();
		for (const [id, entry] of Object.entries(entries)) for (const term of [entry.title, ...(alternatives[id] || [])]) index.set(term.toLowerCase(), id);
		return index;
	}
	/** Renders entry titles as text, leaving definition Markdown independent. */
	function renderGlossary(state) {
		const container = document.createElement('div');
		container.innerHTML = '<h2 id="glossary">Glossary</h2>';
		window.CFSManualAppearance.sections(container);
		const chapter = container.firstElementChild;
		for (const id of state.order) {
			const entry = state.entries[id];
			const section = document.createElement('div');
			section.innerHTML = '<h3 id="' + escape(id) + '">' + escape(entry.title) + '</h3>';
			window.CFSManualAppearance.sections(section);
			section.querySelector('.section-copy').innerHTML = render(entry.markdown, true, id);
			chapter.append(...section.childNodes);
		}
		return container.innerHTML;
	}
	function renderDocument(source, file) {
		if (file === glossaryState().document.file) return snapshot.glossaryError ? '<p>' + escape(snapshot.glossaryError) + '</p>' : renderGlossary(glossaryState());
		const html = render(rulebookSource(source));
		if (!file || !window.CFSManualAppearance) return html;

		// Match Document.lua's section IDs on unmarked chapter headings.
		const stem = file.replace(/\.md$/i, '');
		const documentId = 'document-' + encodeURIComponent(stem).replace(/[!'()*]/g, ch => '%' + ch.charCodeAt(0).toString(16).toUpperCase()).replace(/%/g, '-');
		const template = document.createElement('template');
		template.innerHTML = html;
		let heading = 0;
		let first = true;
		for (const section of template.content.querySelectorAll('.manual-section')) {
			if (section.closest('.manual-container')) continue;
			if (!section.dataset.section) {
				heading++;
				section.dataset.section = first ? documentId : documentId + '-heading-' + heading;
			}
			first = false;
		}
		return template.innerHTML;
	}
    let previewGlossarySnapshot, previewGlossary;
    function glossaryForPreview() {
        if (previewGlossarySnapshot !== snapshot) {
            const state = glossaryState();
            const index = validateGlossary(state.entries, state.alternatives);
            const terms = state.auto_link_terms ? [...index].sort(([left], [right]) => right.length - left.length || left.localeCompare(right)).map(([term, id]) => [term, id, new RegExp('^'+term.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s+'), 'i')]) : [];
            previewGlossary = {state, index, terms};
            previewGlossarySnapshot = snapshot;
        }
        return previewGlossary;
    }
	/** Renders safe Markdown plus the existing style/glossary wrappers, including rich definitions. */
	function render(source, linkGlossary = true, glossaryEntry = null, containerContent = false, inContainer = false, references = undefined, containerStyle = undefined, containerGlossary = undefined) {
        if (!containerContent && (source.includes('<Container') || source.includes('</Container>'))) {
            const environment = {}; md.parse(source, environment);
            const container = document.createElement('div');
            container.innerHTML = window.CFSManualContainers.render(source, (content, inside, style, glossary) => render(content, linkGlossary, glossaryEntry, true, inside, environment.references, style, glossary));
            if (linkGlossary && window.CFSManualAppearance) {
                container.querySelectorAll('.manual-container').forEach(node => window.CFSManualAppearance.sections(node));
                window.CFSManualAppearance.sections(container);
            }
            return container.innerHTML;
        }
		const aliases = new Map();
		for (const match of (snapshot.files['Styles/font-styles.css']?.text || '').matchAll(/\/\*\s*alias:\s*([\w-]+)\s*=\s*([\w-]+)\s*\*\//g)) aliases.set(match[1].toLowerCase(), match[2].toLowerCase());
		const namedStyles = new Set([...styleNames().map(name => name.toLowerCase()), ...aliases.keys()]);
        let glossaryStyle;
        if (containerGlossary) {
            const name = containerGlossary.toLowerCase();
            if (!namedStyles.has(name)) throw new Error('Unknown container glossary style: ' + containerGlossary);
            glossaryStyle = aliases.get(name) || name;
        }
		const styles = new Set([...namedStyles, 'g', 'gx', 'sup', 'u']);
		const marker = 'CFSSTYLE'+Math.random().toString(36).slice(2)+'TOKEN';
		const tags = [];
		const headingIds = new Map();
		for (const match of source.matchAll(/<!-- section: ([a-z0-9-]+)(?:; quicksheet: [a-z0-9-]+)?; source: [0-9]+ -->\r?\n#+ /g)) headingIds.set(source.slice(0,match.index).split('\n').length,match[1]);
		let text = source.replace(/<!-- section:[\s\S]*?-->/g, match => match.replace(/[^\n]/g,''));
		text = text.replace(/(?<!\\)<G text="[^"\r\n]*">[\s\S]*?<\/G>/gi, whole => marker + (tags.push(escape(whole)) - 1) + 'END');
		text = text.replace(/(?<!\\)<(\/?)(:?)([A-Za-z_][A-Za-z0-9_-]*)>/g, (whole,slash,prefix,name) => { if (!(prefix ? namedStyles : styles).has(name.toLowerCase())) return whole; const index=tags.push(escape(whole))-1; return marker+index+'END'; });
        const environment = {headingIds, references};
        const tokens = md.parse(text, environment);
        if (containerStyle) {
            const name = containerStyle.toLowerCase();
            if (!namedStyles.has(name)) throw new Error('Unknown container text style: ' + containerStyle);
            const key = aliases.get(name) || name;
            for (let index = 0; index < tokens.length; index++) {
                const token = tokens[index];
                if (token.type !== 'inline' || ['heading_open', 'th_open'].includes(tokens[index - 1]?.type)) continue;
                const open = new token.constructor('html_inline', '', 0);
                open.content = '<span class="font-' + key + '" data-font-style="' + escape(key) + '" data-inline data-container-text="true">';
                const close = new token.constructor('html_inline', '', 0); close.content = '</span>';
                token.children.unshift(open); token.children.push(close);
            }
        }
        let html = md.renderer.render(tokens, md.options, environment);
		tags.forEach((tag,index) => { html=html.split(marker+index+'END').join(tag); });
		const protectedCode=[];
		html=html.replace(/<pre\b[\s\S]*?<\/pre>|<code\b[\s\S]*?<\/code>/g, code => marker+'CODE'+(protectedCode.push(code)-1)+'END');
		let glossary = null;
		let index = null;
        let terms = [];
        const definitions = new Map();
		if (linkGlossary) { try { const cached = glossaryForPreview(); glossary=cached.state; index=cached.index; terms=cached.terms; } catch (_) { /* Missing glossary must not prevent ordinary Markdown preview. */ } }
        /** Builds the same safe anchor for explicit tags and automatic text matches. */
        function glossaryAnchor(id, inside) {
            if (glossaryStyle) inside = '<span class="font-' + glossaryStyle + '" data-font-style="' + escape(glossaryStyle) + '" data-inline data-container-text="true">' + inside + '</span>';
            const entry = glossary.entries[id];
            if (!definitions.has(id)) definitions.set(id, {html: render(entry.markdown, false), plain: plain(entry.markdown)});
            const definition = definitions.get(id);
            return '<a class="glossary-link" href="#'+escape(id)+'" data-glossary-title="'+escape(entry.title)+'" data-glossary-definition="'+escape(definition.plain)+'" data-glossary-html="'+escape(definition.html)+'" data-glossary-delay="'+glossary.hover_delay_ms+'">'+inside+'</a>';
        }
		html = html.replace(/&lt;G text=&quot;([\s\S]*?)&quot;&gt;([\s\S]*?)&lt;\/G&gt;/gi, (whole, label, target) => {
			const node = document.createElement('div'); node.innerHTML = target;
			const id = index?.get(node.textContent.trim().toLowerCase());
			return id ? glossaryAnchor(id, label) : '<span data-manual-glossary-explicit>' + label + '</span>';
		});
		for (let pass=0;pass<20;pass++) {
			let replaced=false;
			html=html.replace(/&lt;(:?)([A-Za-z_][A-Za-z0-9_-]*)&gt;((?:(?!&lt;\/?:?[A-Za-z_][A-Za-z0-9_-]*&gt;)[\s\S])*?)&lt;\/\1\2&gt;/gi,(whole,prefix,name,inside) => {
				const tag=name.toLowerCase(); if (!(prefix ? namedStyles : styles).has(tag)) return whole; replaced=true;
				const builtin=!prefix && ['g','gx','sup','u'].includes(tag);
				const key=builtin ? tag : (aliases.get(tag) || tag);
				if (builtin && tag === 'gx') return '<span data-manual-glossary-explicit>' + inside + '</span>';
				const styled=builtin&&['sup','u'].includes(tag)?'<'+tag+'>'+inside+'</'+tag+'>':builtin&&tag==='g'?inside:'<span class="font-'+key+'" data-font-style="'+escape(key)+'" data-inline>'+inside+'</span>';
				if (!index || !((builtin && tag === 'g') || (!builtin && key === 'keyword')) || inside.includes('data-glossary-title')) return styled;
				const node=document.createElement('div');node.innerHTML=inside;const id=index.get(node.textContent.trim().toLowerCase());
                if (!id) return glossary.auto_link_terms ? '<span data-manual-glossary-explicit>'+styled+'</span>' : styled;
				return glossaryAnchor(id, styled);
			});
			if(!replaced)break;
		}
		protectedCode.forEach((code,index) => { html=html.split(marker+'CODE'+index+'END').join(code); });
		const container=document.createElement('div');container.innerHTML=html;
		container.querySelectorAll('a[href]').forEach(link => {
			const match = /^([^/#?]+\.md)#([A-Za-z][A-Za-z0-9_-]*)$/i.exec(link.getAttribute('href'));
			let filename;
			try { filename = match && decodeURIComponent(match[1]); } catch (_) { return; }
			if (match && Object.hasOwn(snapshot.files, 'Content/' + filename)) {
				link.setAttribute('href', '#' + match[2]);
				link.dataset.manualAnchor = '';
			}
		});
		container.querySelectorAll('img').forEach(image => { if(inContainer){image.style.display='block';image.style.width='100%';image.style.height='auto';image.style.maxHeight='none';image.style.margin='0';image.style.border='0';image.style.boxSizing='border-box';} const raw=image.getAttribute('src')||'';const referenced=window.CFSManualContainers.imageURL(raw,snapshot.imageCatalog);if(referenced){image.src=referenced;return;}if(/^images\//i.test(raw)){const base=snapshot.context.manualURL.replace(/\/$/,'')+'/Images/';const resolved=new URL(raw.slice(7),base);if(resolved.href.startsWith(base))image.src=freshAsset(resolved.href);else image.removeAttribute('src');} });
		if (!containerContent && linkGlossary && window.CFSManualAppearance) window.CFSManualAppearance.sections(container);
        if (terms.length) {
            /** Mirrors the exporter's word boundaries, including possessive apostrophes. */
            function wordPart(text, position) {
                if (position < 0 || position >= text.length) return false;
                if (/[\uDC00-\uDFFF]/.test(text[position]) && position > 0) position--;
                const code = text.codePointAt(position);
                if (code < 128) return /[A-Za-z0-9_']/.test(text[position]);
                if (code === 0x2019) return true;
                return !(code === 0xA0 || (code >= 0x2000 && code <= 0x206F) || (code >= 0x2190 && code <= 0x2BFF) || (code >= 0x3000 && code <= 0x303F) || code >= 0x1F000);
            }
            const walker = document.createTreeWalker(container, NodeFilter.SHOW_TEXT);
            const nodes = [];
            while (walker.nextNode()) nodes.push(walker.currentNode);
            for (const node of nodes) {
                if (node.parentElement.closest('a, code, pre, h1, h2, h3, h4, h5, h6, th, script, style, [data-manual-glossary-explicit]')) continue;
                let ownEntry = glossaryEntry;
                for (let section = node.parentElement.closest('.manual-section'); section; section = section.parentElement?.closest('.manual-section')) {
                    const id = section.querySelector(':scope > .section-heading > [id]')?.id;
                    if (glossary.entries[id]) { ownEntry = id; break; }
                }
                const text = node.nodeValue;
                const fragment = document.createDocumentFragment();
                let start = 0;
                let position = 0;
                while (position < text.length) {
                    let match = null;
                    if (!wordPart(text, position - 1)) {
                        for (const [, id, pattern] of terms) {
                            const found = pattern.exec(text.slice(position));
                            if (found && !wordPart(text, position + found[0].length)) { match = [found[0], id]; break; }
                        }
                    }
                    if (!match) { position += text.codePointAt(position) > 0xFFFF ? 2 : 1; continue; }
                    const [term, id] = match;
                    if (id !== ownEntry) {
                        fragment.append(document.createTextNode(text.slice(start, position)));
                        const holder = document.createElement('span');
                        holder.innerHTML = glossaryAnchor(id, escape(text.slice(position, position + term.length)));
                        fragment.append(...holder.childNodes);
                        start = position + term.length;
                    }
                    position += term.length;
                }
                if (start) { fragment.append(document.createTextNode(text.slice(start))); node.replaceWith(fragment); }
            }
        }
        container.querySelectorAll('[data-manual-glossary-explicit]').forEach(node => node.replaceWith(...node.childNodes));
		return container.innerHTML;
	}
	/** Lists names from CFS-generated style declarations only. */
	function styleNames() {
		const names = new Map();
		for (const match of (snapshot.files['Styles/font-styles.css']?.text || '').matchAll(/\/\*\s*style:\s*([A-Za-z_][A-Za-z0-9_-]*)\s*\*\//g)) names.set(match[1].toLowerCase(), match[1]);
		return [...names.values()].sort((a, b) => a.localeCompare(b));
	}
	/** Omits captured Quicksheet blocks from the page preview, preserving code examples and line numbers. */
	function rulebookSource(source) {
		const lines = source.replace(/\r\n?/g, '\n').split('\n');
		const codeLines = new Set();
		for (const token of md.parse(source, {})) {
			if ((token.type === 'fence' || token.type === 'code_block') && token.map) {
				for (let line = token.map[0]; line < token.map[1]; line++) codeLines.add(line);
			}
		}
		let captured = false;
		return lines.map((line, index) => {
			if (!codeLines.has(index)) {
				const start = line.match(/^<!-- quicksheet: (.*?) -->$/);
				if (start) {
					const parts = start[1].match(/^(.+); order: (\d+)$/);
					if (!parts || !parts[1].trim() || parts[1] !== parts[1].trim() || !Number.isFinite(Number(parts[2]))) throw new Error('Use <!-- quicksheet: Title; order: 1 --> with a title and a whole-number order.');
					if (captured) throw new Error('Close the current quicksheet before starting another.');
					captured = true;
					return '';
				}
				if (line === '<!-- /quicksheet -->') {
					if (!captured) throw new Error('Quicksheet end marker has no start marker.');
					captured = false;
					return '';
				}
			}
			return captured ? '' : line;
		}).join('\n');
	}
	/** Implements the original endpoint actions using game snapshots and Lua filesystem transactions. */
	async function action(name, values={}) {
		let result;
		if(name==='preview') {
			if (values.file === glossaryState().document.file) {
				const result = await request({action: 'glossary-parse', content: values.content});
				return {ok:true, html:renderGlossary(result.glossary)};
			}
			return {ok:true,html:values.glossary_entry ? render(values.content, true, values.glossary_entry) : renderDocument(values.content, values.file || snapshot.selected)};
		}
		if(name==='save') {
			const path='Content/'+values.file;if(record(path).version!==values.version)throw new Error('Content version changed; reload before saving.');
			await write({[path]:values.content});result={ok:true,version:record(path).version,message:'Content saved.'};
		} else if(name==='order-save') {
			if(record('Content/_ORDER_.txt').version!==values.version)throw new Error('Document order changed; reload first.');
			const names=JSON.parse(values.names);const current=orderState().names;
			if(names.length!==current.length||new Set(names).size!==names.length||names.some(item=>!current.includes(item)))throw new Error('The document list changed; reload first.');
			const newline=record('Content/_ORDER_.txt').text.includes('\r\n')?'\r\n':'\n';await write({'Content/_ORDER_.txt':names.join(newline)+newline});result={ok:true,message:'Document order saved.'};
		} else if(name.startsWith('glossary-')) {
			result = await request({action: 'glossary-edit', operation: name, ...values});
			result.glossary = glossaryState();
		} else if(name==='run') throw new Error('PDF export is not connected to the Card Forge Studio editor yet.');
		else throw new Error('This operation is not connected yet: '+name);
		setTimeout(reportDirty,0);return result;
	}
	/** Populates the original template's dynamic fields before its original admin script executes. */
	function initialize() {
		document.getElementById('manual-appearance-styles').textContent = snapshot.appearanceCSS || '';
		document.getElementById('markdown-preview').classList.add('manual-appearance');
		const app=document.getElementById('admin-app');const order=orderState();const files=Object.keys(snapshot.files).filter(path=>/^Content\/[^/]+\.md$/i.test(path));
		const selected=files.includes('Content/'+snapshot.selected)?snapshot.selected:files[0]?.slice(8);
		app.dataset.file=selected||'';app.dataset.version=selected?record('Content/'+selected).version:'';
		document.getElementById('markdown-editor').value=selected?record('Content/'+selected).text:'';
		for(const id of ['save-content','rename-content','delete-content'])document.getElementById(id).disabled=!selected;
		document.getElementById('game-font-styles').textContent=(snapshot.files['Styles/font-styles.css']?.text||'').replace(/@font-face\s*\{[^{}]*\}/g,'');
		const select=document.getElementById('content-file');
		for(const [index,stem]of order.names.entries()){const path=files.find(path=>path.slice(8,-3)===stem);if(!path)continue;const option=document.createElement('option');option.value=path.slice(8);option.textContent=(index+1)+'. '+stem;option.selected=option.value===selected;select.append(option);}
		const tags=document.querySelector('.tag-grid');const styleSelect=document.getElementById('glossary-document-style');
		for(const name of styleNames()){tags.insertAdjacentHTML('beforeend','<button type="button" class="btn btn-sm btn-outline-secondary" data-wrap-style="'+escape(name)+'"><span class="font-'+name.toLowerCase()+'" data-inline>'+escape(name)+'</span></button>');const option=document.createElement('option');option.value=name;option.textContent=name;styleSelect.append(option);}
		document.getElementById('document-order-data').textContent=JSON.stringify(order);
		document.getElementById('glossary-data').textContent=JSON.stringify(glossaryState());
		const list=document.getElementById('document-order-list');for(const [index,name]of order.names.entries())list.insertAdjacentHTML('beforeend','<li draggable="true" data-document="'+escape(name)+'"><span class="document-position">'+(index+1)+'</span><span class="document-name">'+escape(name)+'</span><button type="button" class="btn btn-sm btn-outline-light" data-order-up aria-label="Move '+escape(name)+' up">↑</button><button type="button" class="btn btn-sm btn-outline-light" data-order-down aria-label="Move '+escape(name)+' down">↓</button></li>');
		document.getElementById('markdown-preview').innerHTML=selected?renderDocument(record('Content/'+selected).text, selected):'';
		document.getElementById('admin-notice').textContent=snapshot.context.gameName;document.getElementById('admin-notice').className='alert alert-secondary';
	}
	/** Handles new/rename/delete using the existing toolbar styling and Lua document service. */
	async function manage(operation) {
		if (settingsDrafts.size) { alert('Let settings finish saving, or correct their save error, before managing files.'); return; }
		if(dirtyReader()&&!confirm('Discard unsaved changes before managing content files?'))return;
		const file=document.getElementById('admin-app').dataset.file;let name=file;let newName;
		if(operation==='delete'){if(!confirm('Delete '+file+'? This removes its document-order entry and may break links or glossary references. This cannot be undone here.'))return;}
		else {const entered=prompt(operation==='create'?'New file name:':'Rename file:',operation==='create'?'':file.replace(/\.md$/i,''));if(entered===null)return;const filename=entered.replace(/\.md$/i,'')+'.md';if(operation==='create')name=filename;else newName=filename;}
		try{const result=await request({action:'documents',operation,name,newName,version:file?record('Content/'+file).version:undefined});await open(result.selected||Object.keys(snapshot.files).find(path=>/^Content\/.*\.md$/i.test(path))?.slice(8)||'',true);}
		catch(error){document.getElementById('admin-notice').textContent=error.message;document.getElementById('admin-notice').className='alert alert-danger';}
	}
	window.CFSManual={request,ack,receive,action,render,open,write,config,styles:styleNames,snapshot:()=>snapshot,setSettingsDirty,hasSettingsDrafts:()=>settingsDrafts.size>0,hasDrafts:()=>!!dirtyReader()||settingsDrafts.size>0,bindDirty(reader){dirtyReader=reader;},reportDirty};
	Object.assign(window.CFSManual, {invalidate, bindLive(handler, ready) { liveHandler = handler; liveReady = ready; }, bindOpenGuard(prepare) { prepareOpen = prepare; }});
	initialize();
	rememberPage();
	let readerTicket = 0;
	/** Embeds the export reader without sharing its IDs, styles or URL with the editor. */
	async function showReader(target) {
		let dialog = document.getElementById('studio-reader');
		if (!dialog) {
			dialog = document.createElement('div'); dialog.id = 'studio-reader'; dialog.className = 'modal fade'; dialog.tabIndex = -1;
			dialog.innerHTML = '<div class="modal-dialog modal-fullscreen"><div class="modal-content"><div class="modal-header"><h2 class="modal-title"></h2><span class="small ms-3" data-reader-status role="status"></span><button type="button" class="btn-close" data-bs-dismiss="modal" aria-label="Back to editor"></button></div><div class="modal-body p-0 d-flex" style="min-height:0"><iframe title="Full manual preview" sandbox="allow-scripts allow-same-origin" style="width:100%;height:100%;border:0;flex:1"></iframe></div></div>';
			dialog.addEventListener('hide.bs.modal', () => { readerTicket++; });
			document.body.append(dialog);
		}
		const ticket = ++readerTicket;
		const frame = dialog.querySelector('iframe');
		const status = dialog.querySelector('[data-reader-status]');
		let selected = target || '', scrollTop = 0, restoreScroll = false;
		if (target === undefined) {
			try {
				const reader = frame.contentWindow;
				selected = reader?.CFSManualReaderPreview?.target || '';
				if (reader?.CFSManualReaderPreview) {
					scrollTop = reader.matchMedia('(min-width: 992px)').matches ? reader.document.getElementById('main').scrollTop : reader.scrollY;
					restoreScroll = true;
				}
			} catch (_) {}
		}
		dialog.querySelector('.modal-title').textContent = snapshot.context.gameName;
		status.textContent = 'Loading saved manual…';
		bootstrap.Modal.getOrCreateInstance(dialog).show();
		try {
			const result = await request({action: 'full-preview'});
			if (ticket !== readerTicket) return;
			const page = new DOMParser().parseFromString(result.html, 'text/html');
			const base = page.createElement('base'); base.href = document.baseURI; page.head.prepend(base);
			for (const [file, css] of [['appearance.css', result.appearanceCSS], ['font-styles.css', (result.fontCSS || '').replace(/@font-face\s*\{[^{}]*\}/g, '')]]) {
				const link = page.querySelector('link[href="css/' + file + '"]');
				const style = page.createElement('style'); style.textContent = (css || '').replace(/<\/style/gi, '<\\/style');
				link.replaceWith(style);
			}
			function resolveImages(root) {
				for (const image of root.querySelectorAll('img')) {
					const raw = image.getAttribute('src') || '';
					const referenced = window.CFSManualContainers.imageURL(raw, result.imageCatalog || snapshot.imageCatalog);
					if (referenced) { image.setAttribute('src', referenced); continue; }
					if (!raw.startsWith('content-images/')) continue;
					const base = snapshot.context.manualURL.replace(/\/$/, '') + '/Images/';
					const url = new URL(raw.slice('content-images/'.length), base);
					if (url.href.startsWith(base)) image.setAttribute('src', freshAsset(url.href));
				}
			}
			resolveImages(page);
			for (const link of page.querySelectorAll('[data-glossary-html]')) {
				const definition = page.createElement('div'); definition.innerHTML = link.getAttribute('data-glossary-html');
				resolveImages(definition); link.setAttribute('data-glossary-html', definition.innerHTML);
			}
			const setup = page.createElement('script');
			setup.textContent = 'window.CFSManualReaderPreview = ' + JSON.stringify({target: selected}).replace(/</g, '\\u003c') + ';';
			page.head.prepend(setup);
			frame.onload = () => {
				if (ticket !== readerTicket) return;
				status.textContent = '';
				if (restoreScroll) {
					const reader = frame.contentWindow;
					const scroller = reader.matchMedia('(min-width: 992px)').matches ? reader.document.getElementById('main') : reader;
					scroller.scrollTo({top: scrollTop, left: 0, behavior: 'instant'});
				}
			};
			frame.srcdoc = '<!doctype html>' + page.documentElement.outerHTML;
		} catch (error) {
			if (ticket === readerTicket) status.textContent = 'Full Preview: ' + error.message;
		}
	}
	document.addEventListener('manual-sources-updated', () => {
		if (document.getElementById('studio-reader')?.classList.contains('show')) showReader();
	});
	document.getElementById('back-to-manual').addEventListener('click',event=>{event.preventDefault();showReader();});
	document.getElementById('preview-quicksheets').addEventListener('click', event => { event.preventDefault(); showReader('view-quicksheets'); });
	document.addEventListener('click', event => {
		const link = event.target.closest?.('a[href^="#"]');
		if (!link || !link.closest('.markdown-preview, .glossary-document-preview')) return;
		const id = link.getAttribute('href').slice(1);
		if (!id || link.id === 'back-to-manual') return;
		event.preventDefault();
		showReader(id);
	});
	document.getElementById('new-content').addEventListener('click',()=>manage('create'));
	document.getElementById('browse-content').addEventListener('click', () => { window.location.href = 'cfsmanual://browse'; });
	document.getElementById('rename-content').addEventListener('click',()=>manage('rename'));
	document.getElementById('delete-content').addEventListener('click',()=>manage('delete'));
	document.addEventListener('input',()=>setTimeout(reportDirty,0));document.addEventListener('change',()=>setTimeout(reportDirty,0));
})();
