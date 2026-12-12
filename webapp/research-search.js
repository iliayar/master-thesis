const query = document.querySelector('#research-query');
const status = document.querySelector('#research-search-status');
const results = document.querySelector('#research-search-results');
const pages = [...document.querySelectorAll('.research-article > section h2 a')];
let entries;

async function loadResearch() {
  const documents = await Promise.all(pages.map(async (link) => {
    const response = await fetch(link.href);
    if (!response.ok) throw new Error(`Could not load ${link.textContent}.`);
    const document = new DOMParser().parseFromString(await response.text(), 'text/html');
    const article = document.querySelector('.research-article');
    if (!article) throw new Error(`Could not read ${link.textContent}.`);
    const parts = [...article.querySelectorAll(':scope > .research-intro, :scope > section')];
    return parts.map((part) => ({
      title: link.textContent.trim(),
      heading: part.querySelector('h2')?.textContent.trim() || '',
      url: link.pathname + (part.id ? `#${encodeURIComponent(part.id)}` : ''),
      text: part.textContent.replace(/\s+/g, ' ').trim(),
    }));
  }));
  return documents.flat();
}

async function search() {
  const term = query.value.trim().toLocaleLowerCase();
  results.replaceChildren();
  if (!term) {
    status.textContent = '';
    return;
  }
  status.textContent = 'Searching…';
  try {
    entries ||= loadResearch();
    const all = await entries;
    if (query.value.trim().toLocaleLowerCase() !== term) return;
    const matches = all.filter((entry) => `${entry.title} ${entry.heading} ${entry.text}`.toLocaleLowerCase().includes(term));
    status.textContent = `${matches.length} ${matches.length === 1 ? 'result' : 'results'}`;
    for (const entry of matches) {
      const item = document.createElement('li');
      const link = document.createElement('a');
      link.href = entry.url;
      link.textContent = entry.heading ? `${entry.title} — ${entry.heading}` : entry.title;
      const snippet = document.createElement('p');
      const position = entry.text.toLocaleLowerCase().indexOf(term);
      const start = Math.max(0, position - 100);
      const end = Math.min(entry.text.length, Math.max(0, position) + term.length + 160);
      snippet.textContent = `${start ? '…' : ''}${entry.text.slice(start, end)}${end < entry.text.length ? '…' : ''}`;
      item.append(link, snippet);
      results.append(item);
    }
  } catch (error) {
    entries = undefined;
    if (query.value.trim().toLocaleLowerCase() === term) status.textContent = `Search unavailable: ${error.message}`;
  }
}

query.addEventListener('input', search);
