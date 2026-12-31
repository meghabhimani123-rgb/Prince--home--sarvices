/* PRINCE HOME SERVICES — scroll reveal helper
   Add this file just before </body> in your HTML.
*/
(() => {
  const items = document.querySelectorAll(
    "section, .service-card, .service, .card, .feature"
  );

  items.forEach((item) => item.classList.add("phs-reveal"));

  if (!("IntersectionObserver" in window)) {
    items.forEach((item) => item.classList.add("phs-visible"));
    return;
  }

  const observer = new IntersectionObserver((entries, obs) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("phs-visible");
        obs.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12, rootMargin: "0px 0px -35px 0px" });

  items.forEach((item) => observer.observe(item));
})();
