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

  const revealTargets = document.querySelectorAll(".services-section, .approach-section, .about-section, .contact-section, .service-card");
  if ("IntersectionObserver" in window && !window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
    const revealObserver = new IntersectionObserver((entries, observer) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("is-visible");
          observer.unobserve(entry.target);
        }
      });
    }, { threshold: 0.12, rootMargin: "0px 0px -30px 0px" });
    revealTargets.forEach((element) => { element.classList.add("reveal"); revealObserver.observe(element); });
  }

  document.getElementById("year").textContent = new Date().getFullYear();

  const form = document.getElementById("contact-form");
  const note = document.getElementById("form-note");
  const submitButton = form.querySelector('button[type="submit"]');
  const supabaseUrl = "https://nzunaazighpxrbarbttb.supabase.co";
  const supabasePublishableKey = "sb_publishable_UaaiIDHimMCt7iyI_QDlJA_8KfacBhW";

  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    if (!form.reportValidity()) return;

    const data = new FormData(form);
    const lead = {
      name: String(data.get("name") || "").trim(),
      email: String(data.get("email") || "").trim(),
      message: String(data.get("message") || "").trim()
    };

    submitButton.disabled = true;
    const originalButtonText = submitButton.innerHTML;
    submitButton.textContent = language === "ar" ? "جارٍ الإرسال..." : "Sending...";

    try {
      const databaseResponse = await fetch(`${supabaseUrl}/rest/v1/leads`, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "apikey": supabasePublishableKey,
          "Authorization": `Bearer ${supabasePublishableKey}`,
          "Prefer": "return=minimal"
        },
        body: JSON.stringify(lead)
      });

      if (!databaseResponse.ok) {
        const details = await databaseResponse.text();
        throw new Error(details || "Database submission failed");
      }

      let emailNoticeSent = true;
      try {
        const emailResponse = await fetch(form.action, {
          method: "POST",
          body: data,
          headers: { "Accept": "application/json" }
        });
        emailNoticeSent = emailResponse.ok;
      } catch (_) {
        emailNoticeSent = false;
      }

      form.reset();
      note.textContent = language === "ar"
        ? (emailNoticeSent
          ? "تم استلام طلبك وحفظه بنجاح. شكراً لتواصلك مع AUTOMIQ."
          : "تم حفظ طلبك بنجاح، لكن تعذر إرسال إشعار البريد الإلكتروني.")
        : (emailNoticeSent
          ? "Your inquiry has been received and saved. Thank you for contacting AUTOMIQ."
          : "Your inquiry was saved, but the email notification could not be sent.");
    } catch (error) {
      console.error("AUTOMIQ contact form error:", error);
      note.textContent = language === "ar"
        ? "تعذر إرسال الطلب الآن. يرجى المحاولة مرة أخرى بعد قليل."
        : "We couldn't submit your inquiry. Please try again shortly.";
    } finally {
      submitButton.disabled = false;
      submitButton.innerHTML = originalButtonText;
    }
  });
})();