// Live demo of the Clippy popup: arrows move, Return or double-click pastes
// into the Notes window, Esc closes, ⇧⌘V (or a click on the desk) reopens.
(() => {
  const items = [
    { kind: 'text', icon: '¶', title: 'Venue moved to the Harbour Room, 3:30 pm.', meta: 'Messages · 2 min · 41 characters' },
    { kind: 'img', icon: '', title: 'Image', meta: 'Screenshot · 6 min · 2880 × 1800' },
    { kind: 'link', icon: '↗', title: 'https://developer.apple.com/design/', meta: 'Safari · 12 min · developer.apple.com' },
    { kind: 'file', icon: 'PDF', title: 'Q4-launch-plan.pdf', meta: 'Finder · 25 min · ~/Documents' },
    { kind: 'color', icon: '', title: '#F25C54', meta: 'Figma · 1 hr · Colour' },
    { kind: 'code', icon: '>_', title: 'git commit -m "Fix paste order"', meta: 'Terminal · 2 hr · 31 characters' },
  ];

  const list = document.getElementById('demoList');
  const popup = document.getElementById('demo');
  const target = document.getElementById('pasteTarget');
  if (!list || !popup || !target) return;

  let sel = 0;

  const render = () => {
    list.innerHTML = items.map((it, i) => `
      <li role="option" id="opt-${i}" aria-selected="${i === sel}" data-i="${i}">
        <span class="th th-${it.kind}" aria-hidden="true">${it.icon}</span>
        <span class="t"><b>${it.title}</b><small>${it.meta}</small></span>
        <span class="n">⌘${i + 1}</span>
      </li>`).join('');
    popup.setAttribute('aria-activedescendant', `opt-${sel}`);
  };

  const paste = (i) => {
    const it = items[i];
    const text = it.kind === 'img' ? '[screenshot.png]' : it.title;
    target.innerHTML = `<span class="flash">${text.replace(/</g, '&lt;')}</span>`;
    setTimeout(() => target.querySelector('.flash')?.classList.remove('flash'), 1200);
    popup.classList.add('closed');
    // Pasted items move to the top, like the real app.
    items.unshift(items.splice(i, 1)[0]);
    sel = 0;
    render();
  };

  const open = () => {
    popup.classList.remove('closed');
    popup.focus({ preventScroll: true });
  };

  popup.addEventListener('keydown', (e) => {
    if (e.key === 'ArrowDown') { sel = Math.min(sel + 1, items.length - 1); render(); e.preventDefault(); }
    else if (e.key === 'ArrowUp') { sel = Math.max(sel - 1, 0); render(); e.preventDefault(); }
    else if (e.key === 'Enter') { paste(sel); e.preventDefault(); }
    else if (e.key === 'Escape') { popup.classList.add('closed'); e.preventDefault(); }
    else if (e.metaKey && /^[1-9]$/.test(e.key) && items[+e.key - 1]) { paste(+e.key - 1); e.preventDefault(); }
  });

  list.addEventListener('click', (e) => {
    const li = e.target.closest('li');
    if (!li) return;
    sel = +li.dataset.i;
    render();
  });
  list.addEventListener('dblclick', (e) => {
    const li = e.target.closest('li');
    if (li) paste(+li.dataset.i);
  });

  document.querySelector('.desk')?.addEventListener('click', (e) => {
    if (popup.classList.contains('closed') && !e.target.closest('.popup')) open();
  });

  document.addEventListener('keydown', (e) => {
    if (e.metaKey && e.shiftKey && e.key.toLowerCase() === 'v') { e.preventDefault(); open(); }
  });

  render();

  // Settings window tabs
  const win = document.getElementById('settingsWin');
  if (win) {
    const tabs = [...win.querySelectorAll('[role="tab"]')];
    tabs.forEach((tab) => tab.addEventListener('click', () => {
      tabs.forEach((t) => t.setAttribute('aria-selected', String(t === tab)));
      win.querySelectorAll('.pane').forEach((p) => { p.hidden = p.dataset.pane !== tab.dataset.tab; });
    }));
  }

  // Keycaps press in sequence while the shortcuts section is on screen.
  const keys = [...document.querySelectorAll('.keyflow .key')];
  const reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (keys.length && !reduce && 'IntersectionObserver' in window) {
    let timer = null;
    const groups = [[0, 1, 2], [3], [4]];
    const run = () => {
      let g = 0;
      timer = setInterval(() => {
        keys.forEach((k) => k.classList.remove('down'));
        if (g < groups.length) groups[g].forEach((i) => keys[i]?.classList.add('down'));
        g = (g + 1) % (groups.length + 1);
      }, 800);
    };
    new IntersectionObserver(([entry]) => {
      if (entry.isIntersecting && !timer) run();
      else if (!entry.isIntersecting && timer) { clearInterval(timer); timer = null; keys.forEach((k) => k.classList.remove('down')); }
    }, { threshold: 0.4 }).observe(document.querySelector('.keyflow'));
  }
})();
