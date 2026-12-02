// The side panel shows either the worst buildings list or search results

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
