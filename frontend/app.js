// If you open index.html straight from the folder, the page uses the
// sample data in fake_data.js. Through the backend it uses real data.
const USE_FAKE_DATA = location.protocol === "file:";
const API_URL = "/api";

// Buildings only show up when zoomed in this far, so each query stays small
const MIN_ZOOM = 16;

const form = document.getElementById("search-form");
const searchType = document.getElementById("search-type");
const searchBox = document.getElementById("search-box");
const message = document.getElementById("message");
const sidePanel = document.getElementById("side");
const sideList = document.getElementById("side-list");
const worstList = document.getElementById("worst-list");
const results = document.getElementById("results");
const mapStatus = document.getElementById("map-status");

const FLAG_TEXT = {
  repeat_heat: "3 or more heat complaints in the last 2 years",
  repeat_pests: "3 or more pest complaints in the last 2 years",
  repeat_water: "3 or more water or leak complaints in the last 2 years",
  open_violations: "Open code violations"
};


// ---------- Map ----------

// Starts on Back Bay
const map = L.map("map").setView([42.3505, -71.0810], 16);
L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
  attribution: "&copy; OpenStreetMap contributors"
}).addTo(map);

const buildingDots = L.layerGroup().addTo(map);  // every building in view
const searchDots = L.layerGroup().addTo(map);    // the searched building and its 311 calls

map.on("moveend", loadBuildings);
loadBuildings();

function dotColor(building) {
  if (building.flags > 0) return "#d44";       // red
  if (building.violations > 0) return "#e90";  // orange
  return "#3a3";                               // green
}

// Gets the buildings in the part of the map you are looking at.
// The backend sends them worst first, so the side list is just the first 10.
async function loadBuildings() {
  buildingDots.clearLayers();
  worstList.innerHTML = "";

  if (map.getZoom() < MIN_ZOOM) {
    mapStatus.textContent = "Zoom in to see buildings.";
    return;
  }

  let data;
  if (USE_FAKE_DATA) {
    data = FAKE_MAP;
  } else {
    const box = map.getBounds();
    const url = API_URL + "/map?south=" + box.getSouth() + "&north=" + box.getNorth()
      + "&west=" + box.getWest() + "&east=" + box.getEast();
    try {
      data = await getJson(url);
    } catch (error) {
      mapStatus.textContent = "Could not load buildings. Is the backend running?";
      return;
    }
  }

  for (const b of data.buildings) {
    const color = dotColor(b);
    const dot = L.circleMarker([b.lat, b.lon], { radius: 7, color: color, fillColor: color, fillOpacity: 0.7 });
    dot.bindTooltip(esc(b.address) + "<br>" + b.violations + " violations, " + b.flags + " warnings");
    dot.on("click", () => openBuilding(b.address));
    dot.addTo(buildingDots);
  }

  let shown = 0;
  for (const b of data.buildings) {
    if (shown === 10) break;
    if (b.flags === 0 && b.violations === 0) continue;
    worstList.innerHTML += `
      <li><a href="#" class="addr-link" data-address="${esc(b.address)}">${esc(b.address)}</a>
        <span class="counts">${b.violations} violations, ${b.flags} warnings</span></li>`;
    shown++;
  }
  if (shown === 0) {
    worstList.innerHTML = "<p>No problems on record here.</p>";
  }

  mapStatus.textContent = data.buildings.length + " buildings in view";
}


// ---------- Searching ----------

searchType.addEventListener("change", () => {
  if (searchType.value === "address") {
    searchBox.placeholder = "124 Commonwealth Ave";
  } else {
    searchBox.placeholder = "Owner or LLC name";
  }
});

form.addEventListener("submit", (event) => {
  event.preventDefault();
  search(searchType.value, searchBox.value.trim());
});

// Any address link in the side panel (worst list or landlord list) opens that building
sidePanel.addEventListener("click", (event) => {
  const link = event.target.closest(".addr-link");
  if (link) {
    event.preventDefault();
    openBuilding(link.dataset.address);
  }
});

function openBuilding(address) {
  searchType.value = "address";
  searchBox.value = address;
  search("address", address);
}

// A landlord search can take a few seconds. If you click something else
// in the meantime, its answer should not replace the newer one.
let latestSearch = 0;

async function search(type, text) {
  latestSearch++;
  const thisSearch = latestSearch;
  message.textContent = "Loading...";
  searchDots.clearLayers();

  let data;
  try {
    if (USE_FAKE_DATA) {
      data = type === "address" ? FAKE_ADDRESS : FAKE_LANDLORD;
    } else {
      data = await getJson(API_URL + "/" + type + "?q=" + encodeURIComponent(text));
    }
  } catch (error) {
    if (thisSearch === latestSearch) {
      message.textContent = "Search failed (" + error.message + "). Is the backend running?";
    }
    return;
  }

  if (thisSearch !== latestSearch) {
    return;
  }

  message.textContent = USE_FAKE_DATA ? "Showing sample data, not real records." : "";
  if (type === "address") {
    showAddress(data);
  } else {
    showLandlord(data);
  }
}

async function getJson(url) {
  const response = await fetch(url);
  if (!response.ok) {
    throw new Error("server returned " + response.status);
  }
  return response.json();
}


// ---------- Side panel ----------

function showResults(html) {
  results.innerHTML = '<a href="#" class="back" id="back-link">&larr; Back to buildings in view</a>' + html;
  results.hidden = false;
  sideList.hidden = true;
  sidePanel.scrollTop = 0;

  document.getElementById("back-link").addEventListener("click", (event) => {
    event.preventDefault();
    showWorstList();
  });
}

function showWorstList() {
  results.hidden = true;
  sideList.hidden = false;
  searchDots.clearLayers();
}

function showAddress(data) {
  if (data.parcel === null) {
    showWorstList();
    message.textContent = "No building found at that address. Check the spelling and include the street number.";
    return;
  }

  const p = data.parcel;
  let html = `
    <div class="box">
      <h2>${esc(data.address)}</h2>
      <p>Owner: <a href="#" id="owner-link">${esc(p.owner_name)}</a></p>
      <p>${esc(p.land_use)}, built ${esc(p.year_built)}</p>
    </div>`;

  if (data.flags.length > 0) {
    html += '<div class="box warning"><h2>Warnings</h2><ul>';
    for (const f of data.flags) {
      const text = FLAG_TEXT[f.flag_type] || f.flag_type;
      html += `<li>${esc(text)} (${f.occurrences}, last on ${esc(f.last_seen)})</li>`;
    }
    html += "</ul></div>";
  }

  const violationRows = [];
  for (const v of data.violations) {
    violationRows.push([v.case_no, v.status, v.status_date, v.description]);
  }
  html += box("Code violations", table(["Case", "Status", "Date", "Description"], violationRows));

  const permitRows = [];
  for (const pm of data.permits) {
    permitRows.push([pm.permit_number, pm.work_type, pm.issued_date, pm.status]);
  }
  html += box("Building permits", table(["Permit", "Work", "Issued", "Status"], permitRows));

  html += box("311 complaints (last year)", complaints311(data.recent_311));

  showResults(html);

  // Clicking the owner shows everything they own
  document.getElementById("owner-link").addEventListener("click", (event) => {
    event.preventDefault();
    searchType.value = "landlord";
    searchBox.value = p.owner_name;
    search("landlord", p.owner_name);
  });

  // Move the map to the building and show the 311 calls around it
  map.setView([data.lat, data.lon], 17);
  L.marker([data.lat, data.lon]).addTo(searchDots).bindPopup(esc(data.address)).openPopup();
  for (const r of data.requests) {
    L.circleMarker([r.lat, r.lon], { radius: 4, color: "#55a" })
      .addTo(searchDots)
      .bindPopup("311: " + esc(r.type) + "<br>" + esc(r.opened));
  }
}

// The rows come sorted by category, with this building first, so we
// start a new small table every time the category changes
function complaints311(rows) {
  if (rows.length === 0) {
    return "<p>None on record.</p>";
  }

  let html = "";
  let category = null;

  for (const r of rows) {
    if (r.category !== category) {
      if (category !== null) {
        html += "</table>";
      }
      category = r.category;
      html += `<h3>${esc(category)} (${r.building_total} at this building, ${r.category_total} in the area)</h3>`;
      html += "<table><tr><th>Date</th><th>Type</th><th>Where</th><th>Fixed in</th></tr>";
    }

    let where = esc(r.address_text);
    let rowClass = "";
    if (r.at_building === 1) {
      where = "<strong>This building</strong>";
      rowClass = "here";
    }

    let fixed = "still open";
    if (r.days_to_close !== null) {
      fixed = r.days_to_close + " days";
    }

    html += `<tr class="${rowClass}"><td>${esc(r.opened)}</td><td>${esc(r.type)}</td><td>${where}</td><td>${fixed}</td></tr>`;
  }

  return html + "</table>";
}

function showLandlord(data) {
  if (data.groups.length === 0) {
    showWorstList();
    message.textContent = "No owners found with that name. Try part of the name, like just the LLC name.";
    return;
  }

  let html = "";
  for (const g of data.groups) {
    let rows = "";
    for (const b of g.buildings) {
      rows += `<tr>
        <td><a href="#" class="addr-link" data-address="${esc(b.address_text)}">${esc(b.address_text)}</a></td>
        <td>${b.violations}</td>
        <td>${b.flagged ? "Yes" : "No"}</td>
      </tr>`;
    }

    html += box(g.example_owner, `
      <p>Mailing address: ${esc(g.mailing_key)}</p>
      <p>${g.parcels} properties under ${g.owner_names} owner names,
         ${g.violations} violations, ${g.flagged_parcels} properties with warnings</p>
      <table><tr><th>Property</th><th>Violations</th><th>Warnings</th></tr>${rows}</table>`);
  }
  showResults(html);
}


// ---------- Helpers ----------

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
