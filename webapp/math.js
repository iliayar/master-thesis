(() => {
  'use strict';

  const delimiters = [
    { left: '$$', right: '$$', display: true },
    { left: '\\[', right: '\\]', display: true },
    { left: '\\(', right: '\\)', display: false },
    { left: '$', right: '$', display: false }
  ];

  function render(root) {
    if (root.closest('pre, code, textarea, .math-ignore')) return;
    renderMathInElement(root, {
      delimiters,
      output: 'mathml',
      trust: false,
      strict: 'error',
      throwOnError: true,
      maxExpand: 200,
      maxSize: 10,
      ignoredClasses: ['katex', 'math-ignore'],
      errorCallback: message => console.warn(message)
    });
  }

  // Tokenize before Markdown consumes backslashes, underscores or line breaks.
  function token(source, block) {
    const delimiter = delimiters.find(d => source.startsWith(d.left));
    if (!delimiter || (block && !delimiter.display)) return;
    if (delimiter.left === '$' && /\s/.test(source[1] || ' ')) return;
    let depth = 0;
    for (let i = delimiter.left.length; i < source.length; i++) {
      if (depth === 0 && source.startsWith(delimiter.right, i)) {
        if (delimiter.left === '$' && (/\s/.test(source[i - 1]) || /\d/.test(source[i + 1] || ''))) continue;
        return { type: block ? 'latexBlock' : 'latexInline', raw: source.slice(0, i + delimiter.right.length) };
      }
      if (source[i] === '\\') i++;
      else if (source[i] === '{') depth++;
      else if (source[i] === '}') depth--;
    }
  }

  if (window.marked) {
    marked.use({ extensions: ['block', 'inline'].map(level => ({
      name: level === 'block' ? 'latexBlock' : 'latexInline',
      level,
      start: source => {
        const index = source.search(level === 'block' ? /\$\$|\\\[/ : /\$|\\\(|\\\[/);
        return index < 0 ? undefined : index;
      },
      tokenizer: source => token(source, level === 'block'),
      renderer: ({ raw }) => {
        const tag = level === 'block' ? 'div' : 'span';
        const text = raw.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
        return `<${tag} class="math-source">${text}</${tag}>`;
      }
    })) });
  }

  window.thesisMath = { render };
  document.querySelectorAll('.research-article').forEach(render);
})();
