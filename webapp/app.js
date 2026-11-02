'use strict';

(() => {
  const $ = (id) => document.getElementById(id);
  const sourceEditors = new Map(['document-source', 'issue-source'].map(
    (id) => [id, window.TypstEditor.attach($(id))],
  ));
  const draftKey = 'typst-review-drafts-v1';
  const state = {
    document: null, issues: [], selected: null, tab: 'document', ready: false,
    filesBusy: new Set(), answersBusy: new Set(), compiling: false,
    drafts: {}, answers: {}, revision: 0, previewRevision: null, previewExpanded: null,
    storageWarning: false, issuePreview: null, issuePreviewGeneration: 0,
  };

  try {
    const stored = JSON.parse(localStorage.getItem(draftKey) || '{}');
    if (stored.files && typeof stored.files === 'object') {
      for (const [path, draft] of Object.entries(stored.files)) {
        if (draft && typeof draft.content === 'string' && typeof draft.version === 'string' && typeof draft.baseContent === 'string') state.drafts[path] = draft;
      }
    }
    if (stored.answers && typeof stored.answers === 'object') {
      for (const [id, answer] of Object.entries(stored.answers)) {
        if (typeof answer === 'string') state.answers[id] = answer;
      }
    }
  } catch { /* An unavailable or invalid store must not prevent opening files. */ }

  function notice(message, error = false) {
    $('notice').textContent = message;
    $('notice').classList.toggle('notice-error', error);
    $('notice').hidden = !message;
  }

  function persist() {
    try {
      localStorage.setItem(draftKey, JSON.stringify({ files: state.drafts, answers: state.answers }));
    } catch {
      if (!state.storageWarning) {
        state.storageWarning = true;
        notice('Browser draft storage is unavailable. Keep this page open and save your changes before leaving.', true);
      }
    }
  }

  function openLogin() {
    $('connection-label').textContent = 'Sign-in required';
    if (!$('login-dialog').open) $('login-dialog').showModal();
    $('login-token').focus();
  }

  async function api(path, options = {}) {
    let response;
    try {
      response = await fetch(path, {
        credentials: 'same-origin', mode: 'same-origin', cache: 'no-store',
        ...options,
        headers: { ...(options.body ? { 'Content-Type': 'application/json' } : {}), ...options.headers },
      });
    } catch {
      throw new Error('Cannot reach the review server. Check your connection, then try again. Your drafts are still here.');
    }
    let data;
    try { data = await response.json(); }
    catch { throw new Error(`The server returned an unreadable response (${response.status}). Your drafts are unchanged.`); }
    if (!response.ok) {
      if (response.status === 401 && path !== '/api/login') openLogin();
      const error = new Error(data.error || `Request failed (${response.status}).`);
      error.status = response.status;
      throw error;
    }
    return data;
  }

  const post = (path, body) => api(path, { method: 'POST', body: JSON.stringify(body) });
  const selectedIssue = () => state.issues.find((issue) => issue.id === state.selected);
  const hasDraft = (path) => Boolean(state.drafts[path]);
  const anyDrafts = () => Object.keys(state.drafts).length > 0 || Object.values(state.answers).some((answer) => answer.length > 0);
  const currentFile = (path) => path === state.document?.path ? state.document : state.issues.find((issue) => issue.path === path);

  function setEditorValue(editor, value) {
    if (editor.value !== value) {
      editor.value = value;
      sourceEditors.get(editor.id)?.refresh();
    }
  }

  function updateDraft(file, content) {
    if (!file) return;
    const previous = state.drafts[file.path];
    const baseContent = previous ? previous.baseContent : file.content;
    if (content === baseContent) delete state.drafts[file.path];
    else state.drafts[file.path] = { content, version: previous ? previous.version : file.version, baseContent };
    persist();
    updateControls();
    renderIssueList();
  }

  function fileStatus(file) {
    if (state.filesBusy.has(file.path)) return 'Saving…';
    const draft = state.drafts[file.path];
    if (draft && draft.version !== file.version) return 'Conflict · local draft kept';
    if (draft) return state.storageWarning ? 'Unsaved changes' : 'Unsaved · draft kept locally';
    return 'Saved';
  }

  function updateControls() {
    if (!state.ready) return;
    const documentBusy = state.filesBusy.has(state.document.path);
    $('document-source').disabled = documentBusy;
    $('document-status').textContent = fileStatus(state.document);
    $('document-status').classList.toggle('is-dirty', hasDraft(state.document.path));
    $('document-save').disabled = documentBusy || !hasDraft(state.document.path);
    $('document-save').textContent = documentBusy ? 'Saving…' : 'Save document';
    $('document-reload').disabled = documentBusy;
    $('document-dirty-dot').hidden = !hasDraft(state.document.path);

    const issue = selectedIssue();
    if (issue) {
      const sourceBusy = state.filesBusy.has(issue.path);
      const answerBusy = state.answersBusy.has(issue.id);
      const dirty = hasDraft(issue.path);
      $('issue-source').disabled = sourceBusy || answerBusy;
      $('issue-source-status').textContent = fileStatus(issue);
      $('issue-source-status').classList.toggle('is-dirty', dirty);
      $('issue-source-badge').textContent = dirty ? ' · unsaved draft' : '';
      $('issue-save').disabled = !dirty || sourceBusy || answerBusy;
      $('issue-save').textContent = sourceBusy ? 'Saving…' : 'Save issue source';
      $('issue-reload').disabled = sourceBusy || answerBusy;
      $('issue-answer').disabled = answerBusy || sourceBusy;
      $('issue-answer').readOnly = issue.status === 'closed';
      $('answer-submit').disabled = issue.status === 'closed' || dirty || sourceBusy || answerBusy || !(state.answers[issue.id] || '').trim();
      $('answer-submit').textContent = answerBusy ? 'Submitting…' : 'Submit reply';
      $('answer-status').textContent = answerBusy ? 'Submitting…' : state.answers[issue.id] ? 'Unsent draft' : '';
      $('answer-restriction').textContent = dirty ? 'Save or reload the issue source before replying.' : '';
      updateIssuePreviewStatus();
    }
    $('compile-button').disabled = state.compiling;
    $('compile-button').textContent = state.compiling ? 'Compiling…' : 'Compile preview';
    $('preview-expanded').disabled = state.compiling;
    $('preview-saved-note').textContent = anyDrafts()
      ? 'You have local drafts. This preview compiles saved files only; unsaved edits and replies are not included.'
      : 'Only saved files are compiled. Unsaved drafts are not included.';
    if (!state.compiling && state.previewRevision !== null) {
      const stale = state.previewRevision !== state.revision;
      const modeChanged = state.previewExpanded !== $('preview-expanded').checked;
      $('preview-status').textContent = stale
        ? 'Saved files have changed since this preview. Compile again to refresh.'
        : modeChanged ? 'Preview settings changed. Compile again to apply them.'
          : `Showing the last compiled snapshot · ${state.previewExpanded ? 'closed issues expanded' : 'default view'}.`;
    }
  }

  function matchingIssues() {
    const filter = $('issue-filter').value;
    return state.issues.filter((issue) => (filter === 'all' || issue.status === filter) && (!$('global-filter').checked || issue.global));
  }

  function renderIssueList() {
    const list = $('issue-list');
    list.replaceChildren();
    const issues = matchingIssues();
    $('issues-empty').hidden = issues.length > 0;
    for (const issue of issues) {
      const button = document.createElement('button');
      button.type = 'button';
      button.className = `issue-list-item${issue.id === state.selected ? ' selected' : ''}`;
      button.dataset.issueId = issue.id;
      if (issue.id === state.selected) button.setAttribute('aria-current', 'true');
      const meta = document.createElement('span');
      meta.className = 'issue-list-meta';
      meta.textContent = `${issue.id} · ${issue.status}${issue.global ? ' · global' : ''}`;
      const title = document.createElement('span');
      title.className = 'issue-list-title';
      title.textContent = issue.title || issue.id;
      button.append(meta, title);
      if (hasDraft(issue.path) || state.answers[issue.id]) {
        const draft = document.createElement('span');
        draft.className = 'issue-draft-label';
        draft.textContent = 'Local draft';
        button.append(draft);
      }
      button.addEventListener('click', () => selectIssue(issue.id));
      list.append(button);
    }
  }

  function updateIssuePreviewStatus() {
    const issue = selectedIssue();
    const preview = state.issuePreview;
    if (!issue || !preview || preview.id !== issue.id) return;
    const busy = preview.status === 'compiling';
    $('issue-preview-refresh').disabled = busy;
    $('issue-preview-refresh').textContent = busy ? 'Compiling…' : preview.status === 'error' ? 'Retry rendering' : 'Refresh rendering';
    let message = busy
      ? 'Compiling saved issue history with Typst…'
      : preview.status === 'error'
        ? 'Rendering failed. You can still edit the source or reply below, then retry.'
        : 'Showing the complete saved history, including all replies and follow-ups.';
    if (preview.version !== issue.version) message = 'This rendering is stale: the saved issue has changed. Refresh to render the latest history.';
    else if (hasDraft(issue.path)) message += ' Unsaved source edits are not included.';
    $('issue-preview-status').textContent = message;
  }

  function renderConversation(issue, force = false) {
    const previous = state.issuePreview;
    if (!force && previous?.id === issue.id && previous.version === issue.version) {
      updateIssuePreviewStatus();
      return;
    }
    const generation = ++state.issuePreviewGeneration;
    const preview = { id: issue.id, version: issue.version, status: 'compiling', generation };
    state.issuePreview = preview;
    // Never retain another issue's pages, including while its request is pending.
    $('issue-conversation').replaceChildren();
    $('issue-preview-error').hidden = true;
    $('issue-preview-diagnostics').hidden = true;
    updateIssuePreviewStatus();
    const current = () => state.issuePreviewGeneration === generation
      && state.selected === preview.id && selectedIssue()?.version === preview.version;
    (async () => {
      try {
        const result = await post(`/api/issues/${encodeURIComponent(issue.id)}/preview`, { version: preview.version });
        if (!current()) return;
        if (result.version !== preview.version) throw new Error('The saved issue changed during rendering. Reload latest and refresh.');
        if (!Array.isArray(result.pages) || !result.pages.length) throw new Error('Typst returned no issue pages.');
        const pages = result.pages.map(previewURL);
        for (const [index, url] of pages.entries()) {
          const figure = document.createElement('figure');
          figure.className = 'issue-preview-page';
          const link = document.createElement('a');
          link.href = url;
          link.target = '_blank';
          link.rel = 'noopener';
          link.title = 'Open typeset issue page for native reading and zoom';
          const image = document.createElement('img');
          image.alt = `${issue.id}, complete typeset conversation, page ${index + 1}. Typst source is available below.`;
          image.addEventListener('error', () => {
            if (!current()) return;
            preview.status = 'error';
            $('issue-preview-error-text').textContent = 'A rendered page could not load or has expired. Retry rendering to get fresh pages.';
            $('issue-preview-error').hidden = false;
            updateIssuePreviewStatus();
          }, { once: true });
          image.src = url;
          link.append(image);
          figure.append(link);
          $('issue-conversation').append(figure);
        }
        preview.status = 'ready';
        $('issue-preview-diagnostics-text').textContent = result.diagnostics || '';
        $('issue-preview-diagnostics').hidden = !result.diagnostics;
      } catch (error) {
        if (!current()) return;
        preview.status = 'error';
        $('issue-preview-error-text').textContent = error.message;
        $('issue-preview-error').hidden = false;
      } finally {
        if (current()) updateIssuePreviewStatus();
      }
    })();
  }

  function renderIssue() {
    const issue = selectedIssue();
    $('issue-detail').hidden = !issue;
    $('issue-unselected').hidden = Boolean(issue);
    if (!issue) {
      state.issuePreviewGeneration++;
      state.issuePreview = null;
      $('issue-conversation').replaceChildren();
      return;
    }
    $('issue-id').textContent = issue.id + (issue.kind ? ` / ${issue.kind}` : '');
    $('issue-status').textContent = issue.status;
    $('issue-status').className = `badge badge-${issue.status}`;
    $('issue-global').hidden = !issue.global;
    $('issue-title').textContent = issue.title || issue.id;
    $('issue-summary').textContent = issue.summary || '';
    $('issue-summary').hidden = !issue.summary;
    if (state.tab === 'issues') renderConversation(issue);
    setEditorValue($('issue-source'), state.drafts[issue.path]?.content ?? issue.content);
    setEditorValue($('issue-answer'), state.answers[issue.id] || '');
    $('issue-source-label').textContent = issue.path;
    $('answer-form').hidden = issue.status === 'closed' && !state.answers[issue.id];
    $('closed-note').hidden = issue.status !== 'closed';
    if (issue.status === 'closed' && state.answers[issue.id]) {
      $('closed-note').textContent = 'This issue is closed, so new replies are disabled. Your unsent reply draft is retained below as read-only text; you can still select and copy it.';
    } else {
      $('closed-note').textContent = 'This issue is closed. Its conversation is available to read; new replies are disabled.';
    }
    updateControls();
  }

  function warnLeavingDrafts(nextLabel) {
    let dirty = false;
    if (state.tab === 'document') dirty = state.document && hasDraft(state.document.path);
    if (state.tab === 'issues') {
      const issue = selectedIssue();
      dirty = issue && (hasDraft(issue.path) || Boolean(state.answers[issue.id]));
    }
    if (!dirty) return true;
    return window.confirm(`You have unsaved changes. They will stay as a local draft while you ${nextLabel}. Continue without saving?`);
  }

  function selectIssue(id) {
    if (state.selected === id) return;
    if (!warnLeavingDrafts('switch issues')) return;
    state.selected = id;
    $('issue-source-details').open = false;
    renderIssueList();
    renderIssue();
  }

  function switchTab(tab) {
    if (tab === state.tab) return;
    if (!warnLeavingDrafts('switch tabs')) return;
    state.tab = tab;
    for (const name of ['document', 'issues', 'preview']) {
      const selected = name === tab;
      $(`panel-${name}`).hidden = !state.ready || !selected;
      $(`tab-${name}`).classList.toggle('active', selected);
      if (selected) $(`tab-${name}`).setAttribute('aria-current', 'page');
      else $(`tab-${name}`).removeAttribute('aria-current');
    }
    if (tab === 'issues') renderIssue();
    updateControls();
  }

  async function loadState() {
    $('load-error').hidden = true;
    if (!state.ready) $('loading').hidden = false;
    try {
      const data = await api('/api/state');
      state.document = data.document;
      state.issues = data.issues;
      state.ready = true;
      $('loading').hidden = true;
      $('connection-label').textContent = 'Connected · local workspace';
      $('issue-count').textContent = String(state.issues.filter((issue) => issue.status === 'open').length);
      $('issues-summary').textContent = `${state.issues.filter((issue) => issue.status === 'open').length} open / ${state.issues.length} total`;
      if (!state.selected || !selectedIssue()) state.selected = matchingIssues()[0]?.id || null;
      setEditorValue($('document-source'), state.drafts[state.document.path]?.content ?? state.document.content);
      for (const name of ['document', 'issues', 'preview']) $(`panel-${name}`).hidden = state.tab !== name;
      renderIssueList();
      renderIssue();
      updateControls();
    } catch (error) {
      $('loading').hidden = true;
      if (error.status !== 401) {
        if (state.ready) notice(error.message, true);
        else {
          $('load-error').hidden = false;
          $('load-error-text').textContent = error.message;
        }
      }
    }
  }

  function updateSavedFile(result) {
    const file = currentFile(result.path);
    if (file) Object.assign(file, result);
    state.revision++;
    if (file && file.path === selectedIssue()?.path) renderConversation(file);
  }

  function conflictMessage(error, action) {
    return error.status === 409
      ? `${action} was not applied: ${error.message} Your local draft is unchanged. Copy it if needed, then use “Reload latest” to deliberately replace it with the current saved source.`
      : `${error.message} Your local draft is unchanged.`;
  }

  async function saveFile(path) {
    const draft = state.drafts[path];
    if (!draft || state.filesBusy.has(path)) return;
    const submitted = { ...draft };
    state.filesBusy.add(path);
    updateControls();
    try {
      const result = await post('/api/file', { path, content: submitted.content, version: submitted.version });
      updateSavedFile(result);
      if (state.drafts[path]?.content === submitted.content) delete state.drafts[path];
      else if (state.drafts[path]) Object.assign(state.drafts[path], { version: result.version, baseContent: result.content });
      persist();
      notice(path === state.document.path
        ? `${path} saved. Compile the document preview when you are ready to read it.`
        : `${path} saved. Its typeset conversation is refreshing.`);
      await loadState();
    } catch (error) {
      notice(conflictMessage(error, 'Save'), true);
    } finally {
      state.filesBusy.delete(path);
      updateControls();
      renderIssueList();
    }
  }

  async function reloadFile(path) {
    if (hasDraft(path) && !window.confirm('Replace this local source draft with the latest saved file? This discards your unsaved source edits. Reply drafts will be kept.')) return;
    state.filesBusy.add(path);
    updateControls();
    try {
      const file = await api(`/api/file?path=${encodeURIComponent(path)}`);
      updateSavedFile(file);
      delete state.drafts[path];
      persist();
      if (path === state.document.path) setEditorValue($('document-source'), file.content);
      else if (selectedIssue()?.path === path) renderIssue();
      notice(`Loaded the latest saved ${path}.`);
      await loadState();
    } catch (error) {
      notice(`Could not reload: ${error.message} Your draft is unchanged.`, true);
    } finally {
      state.filesBusy.delete(path);
      updateControls();
      renderIssueList();
    }
  }

  async function submitAnswer(event) {
    event.preventDefault();
    const issue = selectedIssue();
    const answer = state.answers[issue?.id] || '';
    if (!issue || issue.status === 'closed' || hasDraft(issue.path) || !answer.trim() || state.answersBusy.has(issue.id)) return;
    state.answersBusy.add(issue.id);
    updateControls();
    try {
      const result = await post(`/api/issues/${encodeURIComponent(issue.id)}/answer`, { answer, version: issue.version });
      updateSavedFile(result);
      if (state.answers[issue.id] === answer) delete state.answers[issue.id];
      persist();
      if (state.selected === issue.id) renderIssue();
      notice(`Reply added to ${issue.id}. Your existing conversation is preserved.`);
      await loadState();
    } catch (error) {
      notice(conflictMessage(error, 'Reply'), true);
    } finally {
      state.answersBusy.delete(issue.id);
      updateControls();
      renderIssueList();
    }
  }

  function previewURL(path) {
    const url = new URL(path, window.location.origin);
    if (url.origin !== window.location.origin || !url.pathname.startsWith('/preview/')) throw new Error('The server returned an invalid preview URL.');
    return url.href;
  }

  async function compilePreview() {
    if (state.compiling) return;
    state.compiling = true;
    const expanded = $('preview-expanded').checked;
    const revision = state.revision;
    $('compile-error').hidden = true;
    $('preview-status').textContent = 'Compiling the saved snapshot into SVG pages and PDF…';
    updateControls();
    try {
      const result = await post('/api/compile', { expanded });
      if (!Array.isArray(result.pages) || !result.pages.length) throw new Error('The compiler returned no preview pages.');
      const pages = result.pages.map(previewURL);
      const pdf = previewURL(result.pdf);
      $('preview-pages').replaceChildren();
      pages.forEach((url, index) => {
        const figure = document.createElement('figure');
        figure.className = 'preview-page';
        const image = document.createElement('img');
        image.src = url;
        image.alt = `Typeset document, page ${index + 1}`;
        image.loading = index === 0 ? 'eager' : 'lazy';
        image.addEventListener('error', () => {
          const message = document.createElement('p');
          message.className = 'form-error';
          message.textContent = `Page ${index + 1} could not load. Compile again or open the PDF.`;
          figure.replaceChildren(message);
        }, { once: true });
        const caption = document.createElement('figcaption');
        caption.textContent = `${String(index + 1).padStart(2, '0')} / ${String(pages.length).padStart(2, '0')}`;
        figure.append(image, caption);
        $('preview-pages').append(figure);
      });
      $('pdf-link').href = pdf;
      $('pdf-link').hidden = false;
      $('preview-empty').hidden = true;
      $('compile-diagnostics-text').textContent = result.diagnostics || '';
      $('compile-diagnostics').hidden = !result.diagnostics;
      state.previewRevision = revision;
      state.previewExpanded = expanded;
    } catch (error) {
      $('compile-error-text').textContent = error.message;
      $('compile-error').hidden = false;
      $('preview-status').textContent = state.previewRevision === null ? 'No successful preview yet. Fix the saved source and compile again.' : 'Compilation failed. The previous successful preview is still shown below.';
    } finally {
      state.compiling = false;
      updateControls();
      if (!$('compile-error').hidden) $('preview-status').textContent = state.previewRevision === null ? 'No successful preview yet. Fix the saved source and compile again.' : 'Compilation failed. The previous successful preview is still shown below.';
    }
  }

  $('login-dialog').addEventListener('cancel', (event) => event.preventDefault());
  $('login-form').addEventListener('submit', async (event) => {
    event.preventDefault();
    $('login-submit').disabled = true;
    $('login-submit').textContent = 'Opening…';
    $('login-error').hidden = true;
    try {
      await post('/api/login', { token: $('login-token').value });
      $('login-token').value = '';
      $('login-dialog').close();
      await loadState();
    } catch (error) {
      $('login-error').textContent = error.status === 401 ? 'That token was not accepted. Check the server token and try again.' : error.message;
      $('login-error').hidden = false;
    } finally {
      $('login-submit').disabled = false;
      $('login-submit').textContent = 'Open workspace';
    }
  });

  for (const tab of document.querySelectorAll('[data-tab]')) tab.addEventListener('click', () => switchTab(tab.dataset.tab));
  $('retry-load').addEventListener('click', loadState);
  $('document-source').addEventListener('input', () => updateDraft(state.document, $('document-source').value));
  $('document-save').addEventListener('click', () => saveFile(state.document.path));
  $('document-reload').addEventListener('click', () => reloadFile(state.document.path));
  $('issue-source').addEventListener('input', () => updateDraft(selectedIssue(), $('issue-source').value));
  $('issue-save').addEventListener('click', () => { const issue = selectedIssue(); if (issue) saveFile(issue.path); });
  $('issue-reload').addEventListener('click', () => { const issue = selectedIssue(); if (issue) reloadFile(issue.path); });
  $('issue-preview-refresh').addEventListener('click', () => {
    const issue = selectedIssue();
    if (issue) renderConversation(issue, true);
  });
  $('issue-answer').addEventListener('input', () => {
    const issue = selectedIssue();
    if (!issue) return;
    if ($('issue-answer').value) state.answers[issue.id] = $('issue-answer').value;
    else delete state.answers[issue.id];
    persist();
    updateControls();
    renderIssueList();
  });
  $('answer-form').addEventListener('submit', submitAnswer);
  let previousFilter = $('issue-filter').value;
  let previousGlobal = $('global-filter').checked;
  for (const id of ['issue-filter', 'global-filter']) $(id).addEventListener('change', () => {
    const visible = matchingIssues();
    if (state.selected && !visible.some((issue) => issue.id === state.selected)) {
      if (!warnLeavingDrafts('change filters')) {
        $('issue-filter').value = previousFilter;
        $('global-filter').checked = previousGlobal;
        renderIssueList();
        return;
      }
      state.selected = visible[0]?.id || null;
      $('issue-source-details').open = false;
    } else if (!state.selected) state.selected = visible[0]?.id || null;
    previousFilter = $('issue-filter').value;
    previousGlobal = $('global-filter').checked;
    renderIssueList();
    renderIssue();
  });
  $('compile-button').addEventListener('click', compilePreview);
  $('preview-expanded').addEventListener('change', updateControls);
  window.addEventListener('beforeunload', (event) => {
    if (anyDrafts()) {
      event.preventDefault();
      event.returnValue = '';
    }
  });
  document.addEventListener('keydown', (event) => {
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === 's' && state.ready && !$('login-dialog').open) {
      event.preventDefault();
      if (state.tab === 'document') saveFile(state.document.path);
      else if (state.tab === 'issues' && selectedIssue() && !state.answersBusy.has(state.selected)) saveFile(selectedIssue().path);
    }
  });
  loadState();
})();
