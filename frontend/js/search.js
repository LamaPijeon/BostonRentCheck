// The search bar, and running a search against the backend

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
