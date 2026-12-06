/*
  docc.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  Names the module of the DocC page on <html> as data-module, read from the address, so
  docc.css can give each module its product colour, and marks a module's own page with
  data-module-page, which keeps the dark intro band. DocC changes pages without reloading, so
  both are set again on each change of address.

  It also keeps the on-this-page marker beside the current heading: a bar in the module's
  colour that slides to the item DocC marks active.
*/

function markModule() {
    const pathParts = window.location.pathname.split("/").filter(Boolean);
    const moduleName = pathParts.length > 1 ? pathParts[1] : "";
    document.documentElement.dataset.module = moduleName;
    document.documentElement.toggleAttribute("data-module-page", pathParts.length === 2);
}

markModule();
for (const eventName of ["popstate", "click"]) {
    window.addEventListener(eventName, () => window.setTimeout(markModule, 0));
}

// DocC marks the current heading's item active; the marker moves to it. DocC builds the list
// late and rebuilds it on each page, so a watcher on the page finds each new list, at most once
// a frame.
function placeOnThisPageMarker(pageNav) {
    let marker = pageNav.querySelector(":scope > .us-on-this-page-marker");
    if (!marker) {
        marker = document.createElement("span");
        marker.className = "us-on-this-page-marker";
        marker.setAttribute("aria-hidden", "true");
        pageNav.append(marker);
    }
    const activeItem = pageNav.querySelector(".items li.active");
    marker.hidden = !activeItem;
    if (activeItem) {
        const itemTop = activeItem.getBoundingClientRect().top - pageNav.getBoundingClientRect().top;
        marker.style.setProperty("--us-marker-top", `${itemTop}px`);
        marker.style.setProperty("--us-marker-height", `${activeItem.offsetHeight}px`);
    }
}

function watchOnThisPage() {
    const watchedNavs = new WeakSet();
    let isQueued = false;
    const findNavs = () => {
        isQueued = false;
        for (const pageNav of document.querySelectorAll(".OnThisPageNav")) {
            placeOnThisPageMarker(pageNav);
            if (watchedNavs.has(pageNav)) {
                continue;
            }
            watchedNavs.add(pageNav);
            new MutationObserver(() => placeOnThisPageMarker(pageNav)).observe(pageNav, {
                subtree: true,
                attributeFilter: ["class"],
            });
            // The items move when the list's text reflows, such as once the fonts load.
            if ("ResizeObserver" in window) {
                new ResizeObserver(() => placeOnThisPageMarker(pageNav)).observe(pageNav);
            }
        }
    };
    new MutationObserver(() => {
        if (!isQueued) {
            isQueued = true;
            window.requestAnimationFrame(findNavs);
        }
    }).observe(document.body, { childList: true, subtree: true });
    findNavs();
}

watchOnThisPage();
