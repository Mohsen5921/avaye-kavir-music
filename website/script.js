const menu = document.querySelector(".menu");
const nav = document.querySelector(".header nav");
menu?.addEventListener("click", () => {
  const open = nav.classList.toggle("open");
  menu.setAttribute("aria-expanded", String(open));
});
nav?.querySelectorAll("a").forEach(a => a.addEventListener("click", () => {
  nav.classList.remove("open");
  menu?.setAttribute("aria-expanded", "false");
}));
const search = document.querySelector("#search");
search?.addEventListener("input", e => {
  const q = e.target.value.trim().toLocaleLowerCase("fa");
  document.querySelectorAll(".track").forEach(card => {
    card.hidden = !(card.dataset.search || "").toLocaleLowerCase("fa").includes(q);
  });
});
document.querySelectorAll(".meta button").forEach(button => button.addEventListener("click", () => {
  const active = button.classList.contains("active");
  document.querySelectorAll(".meta button").forEach(b => {
    b.classList.remove("active");
    b.textContent = "▶";
  });
  if (!active) {
    button.classList.add("active");
    button.textContent = "Ⅱ";
  }
  // Demo control only. Connect a licensed audio source for real playback.
}));
document.querySelector("#booking-form")?.addEventListener("submit", e => {
  e.preventDefault();
  document.querySelector("#form-message").textContent =
    "ممنون از درخواستت. این فرم هنوز به سامانهٔ رزرو متصل نیست.";
});