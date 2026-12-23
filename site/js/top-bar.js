/*
  top-bar.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  The top bar's behaviour on every page: the phone menu and the
  appearance switch. site/templates/appearance.html applies the stored appearance before the
  first paint; this changes it, and stores the pick, so it holds for the whole site.
*/

const appearanceStorageKey = "developer.setting.preferredColorScheme";
const appearanceSchemes = ["dark", "light", "auto"];
const systemPrefersLight = window.matchMedia("(prefers-color-scheme: light)");
// Below this width the links are in the menu; it matches the step in css/parts/top-bar.css.
const menuWidth = window.matchMedia("(width < 56.25em)");

function chosenAppearance() {
    return document.documentElement.dataset.scheme ?? "dark";
}

function isDay() {
    return document.documentElement.dataset.theme === "day";
}

// The switch names what it changes to, the choices show the pick, and the browser's own bar on a
// phone takes the page's colour.
function showAppearance() {
    const scheme = chosenAppearance();
    for (const appearanceSwitch of document.querySelectorAll(".us-appearance-switch")) {
        appearanceSwitch.setAttribute("aria-label", `Switch to ${isDay() ? "dark" : "light"} appearance`);
    }
    for (const choice of document.querySelectorAll("[data-appearance]")) {
        choice.setAttribute("aria-pressed", String(choice.dataset.appearance === scheme));
    }
    const themeColour = document.querySelector('meta[name="theme-color"]');
    if (themeColour) {
        themeColour.content = getComputedStyle(document.documentElement).getPropertyValue("--us-bg").trim();
    }
}

function applyAppearance(scheme) {
    const shouldBeDay = scheme === "light" || (scheme === "auto" && systemPrefersLight.matches);
    document.documentElement.dataset.scheme = scheme;
    document.documentElement.dataset.theme = shouldBeDay ? "day" : "night";
    showAppearance();
}

function chooseAppearance(scheme) {
    try {
        window.localStorage.setItem(appearanceStorageKey, scheme);
    } catch {
        // Storage is blocked: the pick lasts for this page.
    }
    applyAppearance(scheme);
}

function setUpAppearance() {
    for (const appearanceSwitch of document.querySelectorAll(".us-appearance-switch")) {
        appearanceSwitch.addEventListener("click", () => chooseAppearance(isDay() ? "dark" : "light"));
    }
    for (const choice of document.querySelectorAll("[data-appearance]")) {
        choice.addEventListener("click", () => chooseAppearance(choice.dataset.appearance));
    }
    systemPrefersLight.addEventListener("change", () => applyAppearance(chosenAppearance()));
    // A pick in another tab reaches this one.
    window.addEventListener("storage", (event) => {
        if (event.key === appearanceStorageKey && appearanceSchemes.includes(event.newValue)) {
            applyAppearance(event.newValue);
        }
    });
    // A page the browser brings back whole, on Back, may be older than the last pick.
    window.addEventListener("pageshow", (event) => {
        if (!event.persisted) {
            return;
        }
        try {
            const scheme = window.localStorage.getItem(appearanceStorageKey);
            if (appearanceSchemes.includes(scheme) && scheme !== chosenAppearance()) {
                applyAppearance(scheme);
            }
        } catch {
            // Storage is blocked: the page keeps what it shows.
        }
    });
    // Also catches a system change since the script in the page's head read it.
    applyAppearance(chosenAppearance());
}

function setUpMenu() {
    const topBar = document.querySelector(".us-top-bar");
    const menuButton = topBar?.querySelector(".us-menu-button");
    const menuPanel = topBar?.querySelector(".us-menu-panel");
    if (!topBar || !menuButton || !menuPanel) {
        return;
    }
    const isOpen = () => topBar.classList.contains("is-menu-open");
    const menuItems = () => [menuButton, ...menuPanel.querySelectorAll("a, button")]
        .filter((item) => item.getClientRects().length > 0);
    const showMenu = (shouldOpen) => {
        topBar.classList.toggle("is-menu-open", shouldOpen);
        menuButton.setAttribute("aria-expanded", String(shouldOpen));
        menuButton.setAttribute("aria-label", shouldOpen ? "Close the menu" : "Open the menu");
        if (!shouldOpen && menuPanel.contains(document.activeElement)) {
            menuButton.focus();
        }
    };
    menuButton.addEventListener("click", () => showMenu(!isOpen()));
    document.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && isOpen()) {
            showMenu(false);
            menuButton.focus();
        }
    });
    // Tab stays in the menu while it covers the page: past the last item comes the button.
    topBar.addEventListener("keydown", (event) => {
        if (event.key !== "Tab" || !isOpen()) {
            return;
        }
        const items = menuItems();
        const edge = event.shiftKey ? items[0] : items.at(-1);
        if (document.activeElement === edge) {
            event.preventDefault();
            (event.shiftKey ? items.at(-1) : items[0]).focus();
        }
    });
    // Past the step the links are back in the bar, so the menu closes.
    menuWidth.addEventListener("change", (event) => {
        if (!event.matches && isOpen()) {
            showMenu(false);
        }
    });
    // A page the browser brings back on Back must not come back under its open menu.
    window.addEventListener("pagehide", () => showMenu(false));
}

setUpMenu();
setUpAppearance();
