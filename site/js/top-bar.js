/*
  top-bar.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  The top bar's behaviour on every page, the DocC pages included: the phone menu and the
  appearance switch. site/templates/appearance.html applies the stored appearance before the
  first paint; this changes it, and stores the pick under DocC's own key and in its words (dark,
  light and auto), so one switch covers the whole site.
*/

const appearanceStorageKey = "developer.setting.preferredColorScheme";
const appearanceThemes = { dark: "night", light: "day", auto: "auto" };
const systemPrefersLight = window.matchMedia("(prefers-color-scheme: light)");
// Below this width the links are in the menu; it matches the step in css/parts/top-bar.css.
const menuWidth = window.matchMedia("(width < 56.25em)");

function chosenAppearance() {
    const theme = document.documentElement.dataset.theme;
    return Object.keys(appearanceThemes).find((scheme) => appearanceThemes[scheme] === theme) ?? "dark";
}

function isDay() {
    const scheme = chosenAppearance();
    return scheme === "light" || (scheme === "auto" && systemPrefersLight.matches);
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
        themeColour.content = isDay() ? "#ffffff" : "#0f172a";
    }
}

function applyAppearance(scheme) {
    document.documentElement.dataset.theme = appearanceThemes[scheme];
    // DocC reads its own setting when it starts and then keeps it in memory. Its footer's choice
    // changes that copy, so the switch picks there too; docc.css hides that footer.
    const doccChoice = document.querySelector(`.color-scheme-toggle input[value="${scheme}"]`);
    if (doccChoice) {
        doccChoice.checked = true;
        doccChoice.dispatchEvent(new Event("input", { bubbles: true }));
    }
    if (document.body.hasAttribute("data-color-scheme")) {
        document.body.dataset.colorScheme = scheme;
    }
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
    systemPrefersLight.addEventListener("change", showAppearance);
    // A pick in another tab reaches this one.
    window.addEventListener("storage", (event) => {
        if (event.key === appearanceStorageKey && Object.hasOwn(appearanceThemes, event.newValue ?? "")) {
            applyAppearance(event.newValue);
        }
    });
    // A page the browser brings back whole, on Back, may be older than the last pick.
    window.addEventListener("pageshow", (event) => {
        if (!event.persisted) {
            return;
        }
        try {
            const scheme = window.localStorage.getItem(appearanceStorageKey) ?? "";
            if (Object.hasOwn(appearanceThemes, scheme) && scheme !== chosenAppearance()) {
                applyAppearance(scheme);
            }
        } catch {
            // Storage is blocked: the page keeps what it shows.
        }
    });
    showAppearance();
}

function setUpMenu() {
    const topBar = document.querySelector(".us-top-bar");
    const menuButton = topBar?.querySelector(".us-menu-button");
    const menuPanel = topBar?.querySelector(".us-menu-panel");
    if (!topBar || !menuButton || !menuPanel) {
        return;
    }
    // The links stay in view until the menu works, so the page reads without the script.
    topBar.classList.add("has-script");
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
