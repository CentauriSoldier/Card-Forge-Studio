'use strict';
(() => {
    const topics = [...document.querySelectorAll('.tutorial-topic')];
    const steps = [...document.querySelectorAll('.tutorial-step')];
    const links = [...document.querySelectorAll('[data-topic-link]')];
    const stepLinks = [...document.querySelectorAll('.step-link')];
    const search = document.getElementById('search');
    const searchView = document.getElementById('search-view');
    const results = document.getElementById('results');
    const status = document.getElementById('status');
    const previous = document.getElementById('previous');
    const next = document.getElementById('next');
    const position = document.getElementById('position');
    const footer = document.querySelector('footer');
    const index = steps.map(step => ({
        id: step.id,
        title: step.dataset.title,
        topic: step.closest('.tutorial-topic').dataset.title,
        text: step.textContent.replace(/\s+/g, ' ').trim()
    }));

    const imageView = document.createElement('dialog');
    imageView.className = 'image-view';
    imageView.setAttribute('aria-label', 'Enlarged tutorial image');
    const closeImage = document.createElement('button');
    closeImage.type = 'button';
    closeImage.className = 'image-view-close';
    closeImage.textContent = 'Close image ×';
    const enlargedImage = document.createElement('img');
    const imageCaption = document.createElement('p');
    imageCaption.className = 'image-view-caption';
    imageView.append(closeImage, enlargedImage, imageCaption);
    document.body.append(imageView);
    let imageTrigger = null;
    let previousOverflow = '';
    closeImage.addEventListener('click', () => imageView.close());
    imageView.addEventListener('click', event => {
        if (event.target === imageView) imageView.close();
    });
    imageView.addEventListener('cancel', event => {
        event.preventDefault();
        imageView.close();
    });
    imageView.addEventListener('close', () => {
        document.body.style.overflow = previousOverflow;
        imageTrigger?.focus({preventScroll: true});
    });
    for (const image of document.querySelectorAll('.lesson-copy img')) {
        image.tabIndex = 0;
        image.setAttribute('role', 'button');
        image.setAttribute('aria-haspopup', 'dialog');
        image.setAttribute('aria-label', 'Enlarge image: ' + (image.alt || 'Tutorial screenshot'));
        image.title = 'Click to enlarge';
        const openImage = () => {
            if (imageView.open) return;
            imageTrigger = image;
            enlargedImage.src = image.getAttribute('src');
            enlargedImage.alt = image.alt;
            enlargedImage.style.setProperty('--image-ratio', image.naturalWidth / Math.max(1, image.naturalHeight));
            imageCaption.textContent = image.closest('figure')?.querySelector('figcaption')?.textContent || image.alt;
            previousOverflow = document.body.style.overflow;
            imageView.showModal();
            document.body.style.overflow = 'hidden';
            closeImage.focus({preventScroll: true});
        };
        image.addEventListener('click', openImage);
        image.addEventListener('keydown', event => {
            if (event.key === 'Enter' || event.key === ' ') {
                event.preventDefault();
                openImage();
            }
        });
    }

    topics.forEach((topic, index) => {
        const navigation = document.createElement('span');
        navigation.className = 'topic-buttons';
        navigation.setAttribute('role', 'group');
        navigation.setAttribute('aria-label', 'Adjacent topics');
        for (const [offset, label] of [[-1, '← Previous topic'], [1, 'Next topic →']]) {
            const target = topics[index + offset];
            if (!target) continue;
            const link = document.createElement('a');
            link.className = 'btn topic-button';
            link.href = '#' + target.querySelector('.tutorial-step').id;
            link.textContent = label;
            link.title = target.dataset.title;
            link.setAttribute('aria-label', label.replace(/[←→]/g, '').trim() + ': ' + target.dataset.title);
            navigation.append(link);
        }
        if (navigation.childElementCount) topic.querySelector('.step-navigation').append(navigation);
    });

    function show(focus = false) {
        const step = steps.find(item => '#' + item.id === location.hash) || steps[0];
        if (!step) return;
        const topic = step.closest('.tutorial-topic');
        search.value = '';
        searchView.hidden = true;
        topics.forEach(item => { item.hidden = item !== topic; });
        steps.forEach(item => { item.hidden = item !== step; });
        links.forEach(link => {
            if (link.dataset.topicLink === topic.dataset.topic) link.setAttribute('aria-current', 'page');
            else link.removeAttribute('aria-current');
        });
        stepLinks.forEach(link => {
            if (link.hash === '#' + step.id) link.setAttribute('aria-current', 'step');
            else link.removeAttribute('aria-current');
        });
        const siblings = [...topic.querySelectorAll('.tutorial-step')];
        const current = siblings.indexOf(step);
        previous.hidden = current === 0;
        next.hidden = current === siblings.length - 1;
        previous.href = current > 0 ? '#' + siblings[current - 1].id : '#';
        next.href = current < siblings.length - 1 ? '#' + siblings[current + 1].id : '#';
        previous.textContent = '← Previous step';
        next.textContent = 'Next step →';
        position.textContent = 'Step ' + (current + 1) + ' of ' + siblings.length;
        footer.hidden = false;
        document.title = step.dataset.title + ' · Tutorials · Card Forge Studio';
        if (focus) step.focus({preventScroll: true});
        window.scrollTo(0, 0);
    }

    search.addEventListener('input', () => {
        const query = search.value.trim().toLowerCase();
        if (!query) { show(); search.focus(); return; }
        topics.forEach(topic => { topic.hidden = true; });
        links.forEach(link => link.removeAttribute('aria-current'));
        searchView.hidden = false;
        footer.hidden = true;
        results.replaceChildren();
        const terms = query.split(/\s+/);
        const matches = index.filter(entry => terms.every(term => (entry.topic + ' ' + entry.text).toLowerCase().includes(term)));
        for (const entry of matches) {
            const link = document.createElement('a');
            link.href = '#' + entry.id;
            const title = document.createElement('strong');
            title.textContent = entry.topic + ' / ' + entry.title;
            const excerpt = document.createElement('small');
            const match = entry.text.toLowerCase().indexOf(terms[0]);
            const start = Math.max(0, match - 65);
            excerpt.textContent = (start ? '…' : '') + entry.text.slice(start, start + 210) + (start + 210 < entry.text.length ? '…' : '');
            link.append(title, excerpt);
            results.append(link);
        }
        status.textContent = matches.length ? matches.length + ' matching steps' : 'No matching steps. Try “drawing”, “styles”, “code”, or “export”.';
    });

    document.addEventListener('click', event => {
        const link = event.target.closest('a[href^="#"]');
        if (link && steps.some(step => '#' + step.id === link.hash) && link.hash === location.hash) show(true);
    });
    document.addEventListener('keydown', event => {
        if (imageView.open) return;
        if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 'f') {
            event.preventDefault(); search.focus(); search.select();
        }
        if (event.key === 'Escape' && document.activeElement === search) { show(); search.focus(); }
    });
    for (const block of document.querySelectorAll('pre')) {
        const code = block.querySelector('code');
        if (!code) continue;
        const button = document.createElement('button');
        button.type = 'button';
        button.textContent = 'Copy';
        button.setAttribute('aria-label', 'Copy example');
        button.addEventListener('click', async () => {
            try {
                if (!navigator.clipboard) throw new Error('Clipboard unavailable.');
                await navigator.clipboard.writeText(code.textContent);
                button.textContent = 'Copied';
            } catch (_) {
                const selection = window.getSelection();
                const range = document.createRange();
                range.selectNodeContents(code);
                selection.removeAllRanges();
                selection.addRange(range);
                button.textContent = 'Press Ctrl+C';
            }
            setTimeout(() => { button.textContent = 'Copy'; }, 2200);
        });
        block.append(button);
    }
    window.addEventListener('hashchange', () => show(true));
    show();
})();
