/* Koloq Docs — client-side search worker */
(function () {
  const input = document.getElementById('search-input');
  const results = document.getElementById('search-results');
  if (!input || !results) return;

  let index = [];
  const searchRoot = document.querySelector('meta[name="search-root"]')?.content || './';
  fetch(searchRoot + 'search-index.json')
    .then(r => r.json()).then(data => { index = data; })
    .catch(() => {});

  input.addEventListener('input', function () {
    const q = this.value.trim().toLowerCase();
    results.innerHTML = '';
    if (!q) return;
    const hits = index.filter(e =>
      e.name.toLowerCase().includes(q) ||
      (e.summary || '').toLowerCase().includes(q)
    ).slice(0, 10);
    hits.forEach(e => {
      const li = document.createElement('li');
      const a = document.createElement('a');
      a.href = searchRoot + e.url;
      a.textContent = e.name + ' (' + e.kind + ')';
      li.appendChild(a);
      results.appendChild(li);
    });
  });

  document.addEventListener('keydown', function (e) {
    if ((e.metaKey || e.ctrlKey) && e.key === 'k') {
      e.preventDefault();
      input.focus();
    } else if (e.key === 'Escape' && document.activeElement === input) {
      input.blur();
      results.innerHTML = '';
    }
  });

  document.addEventListener('click', function (e) {
    if (!input.contains(e.target) && !results.contains(e.target)) {
      results.innerHTML = '';
    }
  });
})();
