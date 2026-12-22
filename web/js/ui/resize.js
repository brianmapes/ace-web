// Draggable dividers between panels; sizes are CSS variables on #layout.
export function initDividers(layout) {
  const vars = { cols: '--col-left', rows: '--row-top', right: '--right-top' };
  for (const div of document.querySelectorAll('.divider')) {
    const kind = div.dataset.split;
    div.addEventListener('pointerdown', (e) => {
      div.setPointerCapture(e.pointerId);
      div.classList.add('active');
      const host = kind === 'right' ? div.parentElement : layout;
      const r = host.getBoundingClientRect();
      const move = (ev) => {
        const frac = kind === 'cols' ? (ev.clientX - r.left) / r.width : (ev.clientY - r.top) / r.height;
        const pct = Math.min(85, Math.max(15, frac * 100));
        (kind === 'right' ? host : layout).style.setProperty(vars[kind], pct + '%');
      };
      const up = () => {
        div.classList.remove('active');
        div.removeEventListener('pointermove', move);
        div.removeEventListener('pointerup', up);
      };
      div.addEventListener('pointermove', move);
      div.addEventListener('pointerup', up);
    });
  }
}
