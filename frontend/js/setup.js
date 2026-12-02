// Settings and the page elements the other files use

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
