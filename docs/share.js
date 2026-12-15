// "Tell a friend": the share sheet where the browser has one, else copy the link.
document.querySelectorAll('[data-share]').forEach((btn) => {
  const label = btn.querySelector('[data-share-label]');
  const url = 'https://mohitkap12-a11y.github.io/clippy/';
  btn.addEventListener('click', async () => {
    if (navigator.share) {
      try { await navigator.share({ title: 'Clippy', text: 'Clipboard history for your Mac', url }); } catch (_) {}
      return;
    }
    try {
      await navigator.clipboard.writeText(url);
      if (label) { label.textContent = 'Link copied ✓'; setTimeout(() => { label.textContent = 'Share link'; }, 2200); }
    } catch (_) { window.prompt('Copy this link:', url); }
  });
});
