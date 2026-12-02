// The map, its dots, and the worst buildings list next to it
// Loaded last, because it fetches the buildings right away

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
