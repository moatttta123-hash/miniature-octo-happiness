(() => {
  const root = document.documentElement;
  const languageButton = document.getElementById("language-toggle");
  const menuButton = document.getElementById("menu-toggle");
  const nav = document.getElementById("nav-links");
  let language = "ar";

  function setLanguage(next) {
    language = next;
    const isArabic = language === "ar";
    root.lang = language;
    root.dir = isArabic ? "rtl" : "ltr";
    document.body.lang = language;
    document.title = isArabic ? "AUTOMIQ — ذكاء يصنع الفرق" : "AUTOMIQ — Intelligence that makes a difference";
    document.querySelectorAll("[data-ar][data-en]").forEach((element) => {
      element.innerHTML = element.dataset[language];
    });
    languageButton.textContent = isArabic ? "EN" : "عربي";
    languageButton.setAttribute("aria-label", isArabic ? "Switch to English" : "التبديل إلى العربية");
  }

  languageButton.addEventListener("click", () => setLanguage(language === "ar" ? "en" : "ar"));
  menuButton.addEventListener("click", () => {
    const open = nav.classList.toggle("open");
    menuButton.setAttribute("aria-expanded", String(open));
    menuButton.setAttribute("aria-label", open ? "Close menu" : "Open menu");
  });
  nav.querySelectorAll("a").forEach((link) => link.addEventListener("click", () => {
    nav.classList.remove("open");
    menuButton.setAttribute("aria-expanded", "false");
  }));

  document.getElementById("year").textContent = new Date().getFullYear();
  document.getElementById("contact-form").addEventListener("submit", (event) => {
    event.preventDefault();
    const note = document.getElementById("form-note");
    note.textContent = language === "ar"
      ? "شكراً لاهتمامك! هذا نموذج واجهة تجريبي ولم يتم إرسال بياناتك."
      : "Thanks for your interest! This is a demo form; your details were not sent.";
  });
})();
