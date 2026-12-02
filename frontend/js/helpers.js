// Small helpers used by the other files

async function getJson(url) {
  const response = await fetch(url);
  if (!response.ok) {
    throw new Error("server returned " + response.status);
  }
  return response.json();
}

function box(title, content) {
  return `<div class="box"><h2>${esc(title)}</h2>${content}</div>`;
}

function table(headers, rows) {
  if (rows.length === 0) {
    return "<p>None on record.</p>";
  }

  let html = "<table><tr>";
  for (const h of headers) {
    html += `<th>${esc(h)}</th>`;
  }
  html += "</tr>";

  for (const row of rows) {
    html += "<tr>";
    for (const cell of row) {
      html += `<td>${esc(cell)}</td>`;
    }
    html += "</tr>";
  }
  return html + "</table>";
}

// Makes text safe to put in HTML, so a name with < or & can not break the page
function esc(text) {
  if (text === null || text === undefined) {
    return "";
  }
  return String(text)
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
}
