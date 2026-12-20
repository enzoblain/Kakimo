// Kakimo's sample plugin: two commands that edit the current page through the plugin API
// described in docs/plugins.md.

const margin = 36;

kakimo.registerCommand({
  id: "insert-date",
  title: "Insert Date",
  run() {
    const page = kakimo.currentPage();
    const size = kakimo.pageSize(page);
    const today = new Date().toISOString().slice(0, 10);
    kakimo.addText(page, {
      text: today,
      x: size.width - margin - 120,
      y: margin / 2,
      width: 120,
      size: 12,
      color: [0.3, 0.3, 0.3, 1],
    });
  },
});

kakimo.registerCommand({
  id: "frame-page",
  title: "Frame Page",
  run() {
    const page = kakimo.currentPage();
    const { width, height } = kakimo.pageSize(page);
    const left = margin;
    const top = margin;
    const right = width - margin;
    const bottom = height - margin;
    kakimo.addStroke(page, {
      points: [
        { x: left, y: top },
        { x: right, y: top },
        { x: right, y: bottom },
        { x: left, y: bottom },
        { x: left, y: top },
      ],
      color: [0.1, 0.2, 0.6, 1],
      width: 1.5,
    });
  },
});
