(() => {
  'use strict';

  const article = document.querySelector('.research-article');
  if (article) {
    for (const target of article.querySelectorAll('section[id], header[id], h1[id], h2[id], h3[id], h4[id], h5[id], h6[id], p[id], li[id]')) {
      const heading = target.matches('section, header') ? target.querySelector(':scope > h1, :scope > h2, :scope > h3, :scope > h4, :scope > h5, :scope > h6') : target;
      if (!heading) continue;
      const labelNode = (heading.querySelector('strong') || heading).cloneNode(true);
      labelNode.querySelectorAll('.discussion-label, .discuss-link').forEach(node => node.remove());
      const label = labelNode.textContent.trim().replace(/\s+/g, ' ').slice(0, 140);
      const url = new URL('/chat.html', location.origin);
      url.searchParams.set('topic', target.id);
      url.searchParams.set('title', label);
      const link = document.createElement('a');
      link.href = url.pathname + url.search;
      link.className = 'discuss-link';
      link.textContent = 'Discuss';
      link.setAttribute('aria-label', `Discuss ${label}`);
      heading.append(' ', link);
    }
    return;
  }

  const form = document.querySelector('#chat-form');
  if (!form) return;
  const draft = document.querySelector('#chat-draft');
  const messages = document.querySelector('#chat-messages');
  const empty = document.querySelector('#chat-empty');
  const status = document.querySelector('#chat-status');
  const working = document.querySelector('#chat-working');
  const sendStatus = document.querySelector('#chat-send-status');
  const send = document.querySelector('#chat-send');
  const topicBox = document.querySelector('#chat-topic');
  const topicLink = document.querySelector('#chat-topic-link');
  const params = new URLSearchParams(location.search);
  let topic = params.get('topic') || '';
  let sending = false;
  let loading = false;
  let renderedMessages = null;
  const draftKey = 'thesis-chat-draft';

  try { draft.value = localStorage.getItem(draftKey) || ''; } catch (_) { /* Storage may be unavailable. */ }
  function saveDraft() {
    try { localStorage.setItem(draftKey, draft.value); } catch (_) {
      document.querySelector('#chat-help').textContent = 'Draft storage is unavailable; keep this page open to retain your text.';
    }
  }
  draft.addEventListener('input', saveDraft);
  if (topic) {
    topicBox.hidden = false;
    topicLink.textContent = params.get('title') || topic;
    topicLink.href = '/proposal-complete.html#' + encodeURIComponent(topic);
  }
  document.querySelector('#chat-clear-topic').addEventListener('click', () => {
    topic = '';
    topicBox.hidden = true;
    history.replaceState(null, '', '/chat.html');
  });

  async function responseError(response) {
    let body;
    try { body = await response.json(); } catch (_) { /* Use HTTP status below. */ }
    return (body && (typeof body.error === 'string' ? body.error : body.error?.message)) || `HTTP ${response.status}`;
  }
  async function refresh() {
    if (loading) return;
    loading = true;
    try {
      const response = await fetch('/api/chat', { cache: 'no-store' });
      if (!response.ok) throw new Error(await responseError(response));
      const data = await response.json();
      const serialized = JSON.stringify(data.messages);
      if (serialized !== renderedMessages) {
        const scrollTop = window.scrollY;
        const atBottom = renderedMessages === null || window.innerHeight + scrollTop >= document.documentElement.scrollHeight - 2;
        const fragment = document.createDocumentFragment();
        for (const message of data.messages) {
          const item = document.createElement('article');
          item.className = `chat-message ${message.role === 'user' ? 'chat-user' : 'chat-assistant'}`;
          const author = document.createElement('h2');
          author.textContent = message.role === 'user' ? 'You' : 'Agent';
          const content = document.createElement('div');
          content.className = 'chat-content';
          content.innerHTML = DOMPurify.sanitize(marked.parse(message.content), {
            ALLOWED_TAGS: ['p', 'br', 'strong', 'em', 'del', 'a', 'code', 'pre', 'blockquote',
              'ul', 'ol', 'li', 'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'hr',
              'table', 'thead', 'tbody', 'tr', 'th', 'td', 'span', 'div'],
            ALLOWED_ATTR: ['href', 'title', 'class', 'start', 'align']
          });
          content.querySelectorAll('.math-source').forEach(thesisMath.render);
          item.append(author, content);
          fragment.append(item);
        }
        messages.replaceChildren(fragment);
        empty.hidden = data.messages.length !== 0;
        renderedMessages = serialized;
        window.scrollTo(0, atBottom ? document.documentElement.scrollHeight : scrollTop);
      }
      status.textContent = `Session: ${data.status}`;
      working.hidden = data.status !== 'working';
    } catch (error) {
      working.hidden = true;
      status.textContent = `Could not refresh conversation: ${error.message}`;
    } finally { loading = false; }
  }
  document.querySelector('#chat-refresh').addEventListener('click', refresh);
  form.addEventListener('submit', async event => {
    event.preventDefault();
    const message = draft.value;
    if (sending || !message.trim()) return;
    sending = true;
    send.disabled = true;
    sendStatus.textContent = 'Sending…';
    try {
      const payload = { message };
      if (topic) payload.topic = topic;
      const response = await fetch('/api/chat', { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) });
      if (!response.ok) throw new Error(await responseError(response));
      if (draft.value === message) { draft.value = ''; saveDraft(); }
      sendStatus.textContent = 'Sent.';
      refresh();
    } catch (error) {
      sendStatus.textContent = `Send failed or could not be confirmed: ${error.message}. Your draft is kept. Refresh the conversation before retrying to avoid a duplicate.`;
    } finally { sending = false; send.disabled = false; }
  });
  refresh();
  setInterval(refresh, 3000);
})();
