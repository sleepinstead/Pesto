// The small browsers on the welcome pages. They only draw: nothing here loads, saves or sends anything.
const all = (selector, inside = document) => [...inside.querySelectorAll(selector)];
const one = (selector, inside = document) => inside.querySelector(selector);
const still = matchMedia("(prefers-reduced-motion: reduce)");

function make(tag, name, text) {
  const e = document.createElement(tag);
  if (name) e.className = name;
  if (text) e.textContent = text;
  return e;
}

function sheet(title, color, lines = 24) {
  const page = make("div", "sheet"), rows = make("div", "lines");
  page.append(make("h2", "", title), rows);
  for (let i = 0; i < lines; i++) rows.append(make("i"));
  if (color) page.style.setProperty("--icon", color);
  return page;
}

// Welcome: the ravioli leans to the pointer.
const ravioli = one(".ravioli img");
if (ravioli) addEventListener("pointermove", (e) => {
  if (still.matches) return;
  ravioli.style.setProperty("--y", `${(e.clientX / innerWidth - 0.5) * 22}deg`);
  ravioli.style.setProperty("--x", `${(0.5 - e.clientY / innerHeight) * 18}deg`);
});

// Profiles: each has its tabs and its color.
const profiles = {
  Home: ["#d94608", ["Recipes", "Garden plan", "Library loans"]],
  Work: ["#0081c3", ["Calendar", "Quarterly report", "Team notes"]],
  Genoa: ["#635daa", ["Train times", "Places to eat", "Old harbor map"]],
};
const dots = one(".profiles");
if (dots) {
  const names = Object.keys(profiles), browser = one(".window"), list = one(".tabs");
  let current = -1;
  const show = (i) => {
    if (i === current) return;
    const [color, tabs] = profiles[names[i]];
    browser.style.setProperty("--tint", color);
    browser.style.setProperty("--from", i < current ? "-24px" : "24px");
    list.replaceChildren(make("p", "name", names[i]), ...tabs.map((t, n) => make("div", n ? "tab" : "tab on")));
    all(".tab", list).forEach((row, n) => row.append(make("span", "", tabs[n])));
    one(".view").replaceChildren(sheet(tabs[0], color));
    if (current >= 0) { list.classList.remove("slide"); void list.offsetWidth; list.classList.add("slide"); }
    all("button", dots).forEach((b, n) => b.setAttribute("aria-pressed", n === i));
    current = i;
  };
  names.forEach((name, i) => {
    const b = make("button");
    b.setAttribute("aria-label", name);
    b.title = name;
    b.onclick = () => show(i);
    dots.append(b);
  });
  show(0);
}

// Command bar: sites, open tabs and commands in one list.
const field = one(".bar input");
if (field) {
  const things = [
    ["Recipes", "Open tab"], ["Train times", "Open tab"], ["wikipedia.org", "Site"], ["Add Split View", "Command"], ["New Profile", "Command"],
    ["Capture Full Page", "Command"], ["Show Reader", "Command"], ["Picture in Picture", "Command"], ["Garden plan", "Open tab"], ["openstreetmap.org", "Site"],
  ];
  const list = one(".bar ul");
  let shown = [], at = 0;
  const pick = (i) => {
    at = i;
    all("li", list).forEach((row, n) => row.setAttribute("aria-selected", n === at));
    field.setAttribute("aria-activedescendant", shown.length ? `row${at}` : "");
  };
  const open = () => {
    if (shown[at]) one(".view").replaceChildren(sheet(shown[at][0], ""));
    field.value = "";
    fill();
  };
  const fill = () => {
    const typed = field.value.trim().toLowerCase();
    shown = things.filter(([name]) => name.toLowerCase().includes(typed)).slice(0, typed ? 4 : 5);
    if (typed && shown.length < 5) shown.push([field.value.trim(), "Search"]);
    list.replaceChildren(...shown.map(([name, kind], i) => {
      const row = make("li");
      row.id = `row${i}`;
      row.setAttribute("role", "option");
      row.append(make("span", "", name), make("span", "", kind));
      row.onpointermove = () => pick(i);
      row.onclick = open;
      return row;
    }));
    pick(0);
  };
  field.oninput = fill;
  field.onkeydown = (e) => {
    if (e.key === "Enter") open();
    else if (e.key === "ArrowDown" && shown.length) pick((at + 1) % shown.length);
    else if (e.key === "ArrowUp" && shown.length) pick((at + shown.length - 1) % shown.length);
    else return;
    e.preventDefault();
  };
  one(".view").append(sheet("Garden plan", ""));
  fill();
}

// Split view: a tab clicked in the sidebar joins the pages, or leaves them.
const splits = all("[data-split]");
if (splits.length) {
  const view = one(".view"), color = (tab) => getComputedStyle(tab).getPropertyValue("--icon");
  let open = splits.slice(0, 2);
  const draw = () => {
    view.replaceChildren(...open.map((tab) => sheet(tab.textContent.trim(), color(tab))));
    splits.forEach((tab) => tab.setAttribute("aria-pressed", open.includes(tab)));
  };
  splits.forEach((tab) => tab.onclick = () => {
    const had = open.includes(tab);
    if (had && open.length === 1) return;
    open = had ? open.filter((t) => t !== tab) : [...open, tab];
    draw();
    if (!had) view.lastChild.classList.add("slide");
  });
  draw();
}

// Privacy: the ads on this page go when they are blocked.
const block = one(".switch");
if (block) {
  one(".window").classList.toggle("motion", !still.matches);
  block.onclick = () => {
    const on = block.getAttribute("aria-checked") !== "true";
    block.setAttribute("aria-checked", on);
    one(".window").classList.toggle("blocks", on);
  };
}
