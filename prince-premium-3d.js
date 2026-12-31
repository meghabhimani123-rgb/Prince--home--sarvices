/* PRINCE HOME SERVICES — PREMIUM 3D MOTION
   Add this script just before </body> in index.html.
   Automatically reveals common sections/cards as visitors scroll.
*/
(() => {
  const selectors = [
    "main section", "section", ".service-card", ".service",
    ".services .card", ".feature-card", ".card"
  ];
  const elements = [...new Set(
    selectors.flatMap((selector) => [...document.querySelectorAll(selector)])
  )];

  elements.forEach((element) => {
    element.classList.add("prince-reveal");

    /* Give likely service cards the premium 3D glass appearance. */
    if (
      element.matches(".service-card, .service, .feature-card") ||
      element.closest(".services")
    ) {
      element.classList.add("prince-3d-card");
    }
  });

  if (!("IntersectionObserver" in window)) {
    elements.forEach((element) => element.classList.add("prince-in"));
    return;
  }

  const observer = new IntersectionObserver((entries, currentObserver) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add("prince-in");
        currentObserver.unobserve(entry.target);
      }
    });
  }, { threshold: 0.12, rootMargin: "0px 0px -30px 0px" });

  elements.forEach((element) => observer.observe(element));
})();
