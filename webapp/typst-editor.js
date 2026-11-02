(() => {
  'use strict';

  const editors = new WeakMap();
  const keywords = new Set([
    'let', 'set', 'show', 'if', 'else', 'for', 'in', 'while', 'break',
    'continue', 'return', 'import', 'include', 'as', 'context', 'and',
    'or', 'not', 'true', 'false', 'none', 'auto',
  ]);
  const identifier = /[\p{L}_][\p{L}\p{N}_-]*/uy;
  const number = /(?:\d+(?:\.\d*)?|\.\d+)(?:e[+-]?\d+)?(?:pt|mm|cm|in|em|rem|fr|deg|rad|ms|s|%)?/iy;
  const heading = /[ \t]*={1,6}(?=[ \t\r\n]|$)/y;
  const wordCharacter = /[\p{L}\p{N}_-]/u;

  // This is deliberately lexical: incomplete source remains editable, and no
  // source is interpreted as HTML or passed to a compiler here.
  function highlight(source, document) {
    const fragment = document.createDocumentFragment();
    let plainStart = 0;
    let index = 0;
    let codeLine = false;
    let codeDepth = 0;

    function span(text, kind) {
      const node = document.createElement('span');
      node.className = `typst-token-${kind}`;
      node.append(document.createTextNode(text));
      return node;
    }

    function token(end, kind, node) {
      if (index > plainStart) fragment.append(document.createTextNode(source.slice(plainStart, index)));
      fragment.append(node || span(source.slice(index, end), kind));
      index = end;
      plainStart = end;
    }

    while (index < source.length) {
      const char = source[index];
      const next = source[index + 1];
      if (source.startsWith('//', index)) {
        const newline = source.indexOf('\n', index + 2);
        token(newline < 0 ? source.length : newline, 'comment');
      } else if (source.startsWith('/*', index)) {
        let end = index + 2;
        let depth = 1;
        while (end < source.length && depth) {
          if (source.startsWith('/*', end)) { depth++; end += 2; }
          else if (source.startsWith('*/', end)) { depth--; end += 2; }
          else end++;
        }
        token(end, 'comment');
      } else if (char === '`') {
        let end = index + 1;
        while (source[end] === '`') end++;
        const fence = source.slice(index, end);
        let close = source.indexOf(fence, end);
        // A longer backtick run is not a closing delimiter for a shorter one.
        while (close >= 0 && (source[close - 1] === '`' || source[close + fence.length] === '`')) {
          close = source.indexOf(fence, close + fence.length);
        }
        token(close < 0 ? source.length : close + fence.length, 'raw');
      } else if (char === '"') {
        const string = document.createElement('span');
        string.className = 'typst-token-string';
        let end = index + 1;
        let chunk = index;
        while (end < source.length) {
          if (source[end] === '\\') {
            string.append(document.createTextNode(source.slice(chunk, end)));
            let escapeEnd = Math.min(end + 2, source.length);
            if (source.startsWith('\\u{', end)) {
              const close = source.indexOf('}', end + 3);
              if (close >= 0) escapeEnd = close + 1;
            }
            string.append(span(source.slice(end, escapeEnd), 'escape'));
            end = escapeEnd;
            chunk = end;
          } else if (source[end++] === '"') break;
        }
        string.append(document.createTextNode(source.slice(chunk, end)));
        token(end, 'string', string);
      } else if (char === '\\' && next !== undefined) {
        token(index + 2, 'escape');
      } else if (char === '#' && next !== undefined) {
        identifier.lastIndex = index + 1;
        const match = identifier.exec(source);
        if (match) {
          codeLine = true;
          token(identifier.lastIndex, keywords.has(match[0]) ? 'keyword' : 'command');
        } else {
          token(index + 1, 'command');
        }
      } else if ((index === 0 || source[index - 1] === '\n') && (char === '=' || char === ' ' || char === '\t')) {
        heading.lastIndex = index;
        const match = heading.exec(source);
        if (match) token(heading.lastIndex, 'heading');
        else index++;
      } else if ('()[]{}'.includes(char)) {
        if (char === '(' || char === '{') codeDepth++;
        if (char === ')' || char === '}') codeDepth = Math.max(0, codeDepth - 1);
        token(index + 1, 'delimiter');
      } else if (char === '$') {
        token(index + 1, 'math');
      } else if ((char === '*' || char === '_') && !(wordCharacter.test(source[index - 1] || '') && wordCharacter.test(next || ''))) {
        token(index + 1, 'emphasis');
      } else if ((/\d/.test(char) || (char === '.' && /\d/.test(next || ''))) && !wordCharacter.test(source[index - 1] || '')) {
        number.lastIndex = index;
        const match = number.exec(source);
        if (match) token(number.lastIndex, 'number');
        else index++;
      } else {
        identifier.lastIndex = index;
        const match = identifier.exec(source);
        if (match) {
          if ((codeLine || codeDepth) && keywords.has(match[0])) token(identifier.lastIndex, 'keyword');
          else index = identifier.lastIndex;
        } else {
          if (char === '\n') codeLine = false;
          index++;
        }
      }
    }
    if (plainStart < source.length) fragment.append(document.createTextNode(source.slice(plainStart)));
    // The extra line gives a trailing newline the same line box as a textarea.
    fragment.append(document.createTextNode('\n'));
    return fragment;
  }

  function attach(textarea) {
    if (!(textarea instanceof HTMLTextAreaElement)) throw new TypeError('TypstEditor.attach requires a textarea');
    if (editors.has(textarea)) return editors.get(textarea);

    const api = { refresh() {} };
    editors.set(textarea, api);
    // Do not hide native text unless alignment and the scoped stylesheet exist.
    if (!window.ResizeObserver || !window.CSS || !CSS.supports('color', 'transparent') ||
        getComputedStyle(textarea).getPropertyValue('--typst-editor-ready').trim() !== '1') return api;

    const document = textarea.ownerDocument;
    const wrapper = document.createElement('div');
    wrapper.className = 'typst-editor';
    const viewport = document.createElement('div');
    viewport.className = 'typst-editor-viewport';
    viewport.setAttribute('aria-hidden', 'true');
    const mirror = document.createElement('pre');
    mirror.className = 'typst-editor-mirror';
    viewport.append(mirror);
    textarea.before(wrapper);
    wrapper.append(viewport, textarea);
    textarea.classList.add('typst-editor-input');

    let value = null;
    let frame = null;
    function scroll() {
      mirror.style.transform = `translate(${-textarea.scrollLeft}px, ${-textarea.scrollTop}px)`;
    }
    function refresh() {
      const style = getComputedStyle(textarea);
      // clientWidth excludes the scrollbar; matching just the outer width can
      // otherwise wrap one character too late on desktop browsers.
      viewport.style.left = `${textarea.offsetLeft + textarea.clientLeft}px`;
      viewport.style.top = `${textarea.offsetTop + textarea.clientTop}px`;
      viewport.style.width = `${textarea.clientWidth}px`;
      viewport.style.height = `${textarea.clientHeight}px`;
      mirror.style.width = `${textarea.clientWidth}px`;
      for (const property of [
        'fontFamily', 'fontSize', 'fontWeight', 'fontStyle', 'fontVariant',
        'fontStretch', 'fontKerning', 'fontFeatureSettings', 'fontVariationSettings',
        'lineHeight', 'letterSpacing', 'wordSpacing', 'textIndent', 'textAlign',
        'textTransform', 'textRendering', 'direction', 'tabSize',
        'paddingTop', 'paddingRight', 'paddingBottom', 'paddingLeft',
      ]) mirror.style[property] = style[property];
      if (value !== textarea.value) {
        value = textarea.value;
        mirror.replaceChildren(highlight(value, document));
      }
      scroll();
    }
    function schedule() {
      if (frame !== null) return;
      frame = requestAnimationFrame(() => { frame = null; refresh(); });
    }

    api.refresh = refresh;
    textarea.addEventListener('input', schedule);
    textarea.addEventListener('compositionstart', schedule);
    textarea.addEventListener('compositionupdate', schedule);
    textarea.addEventListener('compositionend', schedule);
    textarea.addEventListener('scroll', scroll, { passive: true });
    const observer = new ResizeObserver(schedule);
    observer.observe(textarea);
    window.addEventListener('resize', schedule, { passive: true });
    if (document.fonts) document.fonts.addEventListener('loadingdone', schedule);
    refresh();
    wrapper.classList.add('typst-editor-active');
    return api;
  }

  window.TypstEditor = Object.freeze({ attach });
})();
