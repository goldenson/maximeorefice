// Wrap content tables in a horizontally scrollable container so wide tables
// scroll on mobile instead of crushing. Tables already wrapped (e.g. the
// health include) are skipped.
document.querySelectorAll(".page-content table").forEach((table) => {
  if (table.closest(".table-scroll")) return;
  const wrap = document.createElement("div");
  wrap.className = "table-scroll";
  table.parentNode.insertBefore(wrap, table);
  wrap.appendChild(table);
});

// Align columns by content: text left, numbers (kg, times, dates, scores) right,
// so values line up and compare at a glance. Overrides the centered alignment
// kramdown writes inline from `:---:` separators.
const NUMERIC = /^[≤≥<>~≈+-]?\s*[€$£]?\s*\d[\d\s'’",.:/h-]*\s*(kg|lb|lbs|%|min|s|km|m|reps?|cal|€|\$|£|chf|eur|usd)?$/i;

document.querySelectorAll(".page-content table").forEach((table) => {
  const rows = Array.from(table.querySelectorAll("tbody tr"));
  if (rows.length === 0) return;
  const columns = Math.max(...rows.map((r) => r.cells.length));

  for (let c = 0; c < columns; c++) {
    const cells = rows.map((r) => r.cells[c]).filter(Boolean);
    // placeholders ("", "€", "$", "-", "?") don't decide the column type
    const filled = cells.filter((cell) => !/^[\s€$£?–—-]*$/.test(cell.textContent));
    const numeric = filled.length > 0 && filled.every((cell) => NUMERIC.test(cell.textContent.trim()));
    const align = numeric ? "num" : "text";

    cells.forEach((cell) => cell.classList.add(`col-${align}`));
    const head = table.tHead?.rows[0]?.cells[c];
    if (head) head.classList.add(`col-${align}`);
  }
});
