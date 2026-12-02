// Opening index.html straight from the folder shows sample data.
// Going through the backend at http://localhost:5001 shows real data.
const USE_FAKE_DATA = location.protocol === "file:";
const API_URL = "/api";

// Buildings only load when zoomed in this far, so each query stays small
const MIN_ZOOM = 16;

const form = document.getElementById("search-form");
const searchType = document.getElementById("search-type");
const searchBox = document.getElementById("search-box");
const message = document.getElementById("message");
const results = document.getElementById("results");
const sideList = document.getElementById("side-list");
const worstList = document.getElementById("worst-list");
const mapStatus = document.getElementById("map-status");

const COLORS = { red: "#d44", orange: "#e90", green: "#3a3" };

const FLAG_TEXT = {
  repeat_heat: "3 or more heat complaints in the last 2 years",
  repeat_pests: "3 or more pest complaints in the last 2 years",
  repeat_water: "3 or more water or leak complaints in the last 2 years",
  open_violations: "Open code violations"
};

// The map is the home screen. It starts on Back Bay.
const map = L.map("map").setView([42.3505, -71.0810], 16);
L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
  attribution: "&copy; OpenStreetMap contributors"
}).addTo(map);

const buildingLayer = L.layerGroup().addTo(map); // dots for every building in view
const detailLayer = L.layerGroup().addTo(map);   // the picked building and its 311 calls

map.on("moveend", loadBuildings);
loadBuildings();

// Change the example text when switching between address and landlord
searchType.addEventListener("change", () => {
  searchBox.placeholder = searchType.value === "address" ? "124 Commonwealth Ave" : "Owner or LLC name";
});

form.addEventListener("submit", (event) => {
  event.preventDefault();
  search(searchType.value, searchBox.value.trim());
});

// Loads the buildings inside the part of the map you are looking at.
// The backend sends them worst first, so the side list is just the top 10.
async function loadBuildings() {
  if (map.getZoom() < MIN_ZOOM) {
    buildingLayer.clearLayers();
    worstList.innerHTML = "";
    mapStatus.textContent = "Zoom in to see buildings.";
    return;
  }

  const b = map.getBounds();
  const query = `south=${b.getSouth()}&west=${b.getWest()}&north=${b.getNorth()}&east=${b.getEast()}`;

  try {
    const data = USE_FAKE_DATA ? FAKE_MAP : await getJson(`${API_URL}/map?${query}`);
    buildingLayer.clearLayers();

    for (const bldg of data.buildings) {
      const color = bldg.flags > 0 ? "red" : bldg.violations > 0 ? "orange" : "green";
      L.circleMarker([bldg.lat, bldg.lon], {
        radius: 7, color: COLORS[color], fillColor: COLORS[color], fillOpacity: 0.7
      })
        .addTo(buildingLayer)
        .bindTooltip(`${esc(bldg.address)}<br>${bldg.violations} violations, ${bldg.flags} warnings`)
        .on("click", () => pickBuilding(bldg.address));
    }

    const worst = data.buildings.filter(x => x.flags > 0 || x.violations > 0).slice(0, 10);
    worstList.innerHTML = worst.length === 0
      ? "<p>No problems on record here.</p>"
      : worst.map(x => `
          <li data-address="${esc(x.address)}">
            <span class="name">${esc(x.address)}</span>
            <span class="counts">${x.violations} violations, ${x.flags} warnings</span>
          </li>`).join("");

    mapStatus.textContent = `${data.buildings.length} buildings in view`;
  } catch (error) {
    mapStatus.textContent = "Could not load buildings. Check that the backend is running.";
  }
}

// Clicking a building in the side list opens it
worstList.addEventListener("click", (event) => {
  const li = event.target.closest("li");
  if (li) {
    pickBuilding(li.dataset.address);
  }
});

function pickBuilding(address) {
  searchType.value = "address";
  searchBox.value = address;
  search("address", address);
}

async function search(type, query) {
  message.textContent = USE_FAKE_DATA ? "Showing sample data, not real records." : "";
  detailLayer.clearLayers();

  try {
    const data = USE_FAKE_DATA
      ? (type === "address" ? FAKE_ADDRESS : FAKE_LANDLORD)
      : await getJson(`${API_URL}/${type}?q=${encodeURIComponent(query)}`);

    if (type === "address") {
      showAddress(data);
    } else {
      showLandlord(data);
    }
  } catch (error) {
    message.textContent = "Search failed: " + error.message + ". Check that the backend is running.";
  }
}

async function getJson(url) {
  const response = await fetch(url);
  if (!response.ok) {
    throw new Error("server returned " + response.status);
  }
  return response.json();
}

// Puts search results in the side panel, with a link back to the list
function showResults(html) {
  results.innerHTML = `<a href="#" class="back" id="back-link">&larr; Back to buildings in view</a>` + html;
  results.hidden = false;
  sideList.hidden = true;
  document.getElementById("side").scrollTop = 0;

  document.getElementById("back-link").addEventListener("click", (event) => {
    event.preventDefault();
    results.hidden = true;
    sideList.hidden = false;
    detailLayer.clearLayers();
  });
}

function showAddress(data) {
  if (!data || !data.parcel) {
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
    html += `<div class="box warning"><h2>Warnings</h2><ul>`;
    for (const f of data.flags) {
      html += `<li>${esc(FLAG_TEXT[f.flag_type] || f.flag_type)} (${f.occurrences}, last on ${esc(f.last_seen)})</li>`;
    }
    html += `</ul></div>`;
  }

  html += box("Code violations",
    table(["Case", "Status", "Date", "Description"],
      data.violations.map(v => [v.case_no, v.status, v.status_date, v.description])));

  html += box("Building permits",
    table(["Permit", "Work", "Issued", "Status"],
      data.permits.map(pm => [pm.permit_number, pm.work_type, pm.issued_date, pm.status])));

  html += box("311 complaints nearby (last year)",
    table(["Category", "Complaints"],
      data.nearby_311.map(c => [c.category, c.count])));

  showResults(html);

  // Clicking the owner searches for everything they own
  document.getElementById("owner-link").addEventListener("click", (event) => {
    event.preventDefault();
    searchType.value = "landlord";
    searchBox.value = p.owner_name;
    search("landlord", p.owner_name);
  });

  // Move the map to the building and show the 311 calls around it
  map.setView([data.lat, data.lon], 17);
  L.marker([data.lat, data.lon]).addTo(detailLayer).bindPopup(esc(data.address)).openPopup();
  for (const r of data.requests) {
    L.circleMarker([r.lat, r.lon], { radius: 4, color: "#55a" })
      .addTo(detailLayer)
      .bindPopup(`311: ${esc(r.type)}<br>${esc(r.opened)}`);
  }
}

function showLandlord(data) {
  if (!data || data.groups.length === 0) {
    message.textContent = "No owners found with that name. Try part of the name, like just the LLC name.";
    return;
  }

  let html = "";
  for (const g of data.groups) {
    html += box(g.example_owner, `
      <p>Mailing address: ${esc(g.mailing_key)}</p>
      <p>${g.parcels} properties under ${g.owner_names} owner names,
         ${g.violations} violations, ${g.flagged_parcels} properties with warnings</p>
      ${table(["Property", "Violations", "Warnings"],
        g.buildings.map(b => [b.address_text, b.violations, b.flagged ? "Yes" : "No"]))}`);
  }
  showResults(html);
}

// Small helpers for building HTML

function box(title, content) {
  return `<div class="box"><h2>${esc(title)}</h2>${content}</div>`;
}

function table(headers, rows) {
  if (rows.length === 0) {
    return "<p>None on record.</p>";
  }
  let html = "<table><tr>" + headers.map(h => `<th>${esc(h)}</th>`).join("") + "</tr>";
  for (const row of rows) {
    html += "<tr>" + row.map(cell => `<td>${esc(cell)}</td>`).join("") + "</tr>";
  }
  return html + "</table>";
}

// Stops names or addresses with < or & from breaking the page
function esc(text) {
  return String(text ?? "").replace(/[&<>"]/g, c =>
    ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
}
