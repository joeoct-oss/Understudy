/*
  documentation.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  The documentation pages' navigator: the top bar's button folds it on a wide screen and opens it
  over the page on a narrow one, and its filter searches every page of the three products. Without
  this script the navigator is a plain list of links.
*/

const foldStorageKey = "understudy.navigator";
// From this width the navigator is a column; it matches the step in css/documentation.css.
const columnWidth = window.matchMedia("(width >= 56.25em)");
const resultLimit = 60;

function setUpNavigator() {
    const layout = document.querySelector(".docs-layout");
    const navigatorPanel = layout?.querySelector(".docs-navigator");
    const navigatorButton = document.querySelector(".us-navigator-button");
    const closeButton = navigatorPanel?.querySelector(".docs-navigator-close");
    const backdrop = layout?.querySelector(".docs-backdrop");
    if (!navigatorPanel || !navigatorButton || !closeButton || !backdrop) {
        return () => {};
    }
    const root = document.documentElement;
    // While the navigator covers the page, only it takes focus and presses.
    const covered = [
        document.querySelector(".us-skip-link"),
        document.querySelector(".us-top-bar"),
        layout.querySelector(".docs-main"),
    ];
    const isOpen = () => layout.classList.contains("is-navigator-open");
    const showButton = () => {
        const isShown = columnWidth.matches ? !root.classList.contains("is-navigator-folded") : isOpen();
        navigatorButton.setAttribute("aria-expanded", String(isShown));
    };
    const showDrawer = (shouldOpen) => {
        const wasOpen = isOpen();
        layout.classList.toggle("is-navigator-open", shouldOpen);
        backdrop.hidden = !shouldOpen;
        for (const element of covered) {
            element?.toggleAttribute("inert", shouldOpen);
        }
        if (shouldOpen) {
            closeButton.focus();
        } else if (wasOpen && !columnWidth.matches) {
            navigatorButton.focus();
        }
        showButton();
    };
    const fold = (shouldFold) => {
        root.classList.toggle("is-navigator-folded", shouldFold);
        try {
            window.localStorage.setItem(foldStorageKey, shouldFold ? "folded" : "shown");
        } catch {
            // Storage is blocked: the choice lasts for this page.
        }
        showButton();
    };
    navigatorButton.disabled = false;
    navigatorButton.setAttribute("aria-controls", navigatorPanel.id);
    navigatorButton.addEventListener("click", () => {
        if (columnWidth.matches) {
            fold(!root.classList.contains("is-navigator-folded"));
        } else {
            showDrawer(true);
        }
    });
    closeButton.addEventListener("click", () => showDrawer(false));
    backdrop.addEventListener("click", () => showDrawer(false));
    navigatorPanel.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && !event.defaultPrevented && isOpen()) {
            showDrawer(false);
        }
    });
    columnWidth.addEventListener("change", () => showDrawer(false));
    // A page the browser brings back on Back must not come back under its open navigator.
    window.addEventListener("pagehide", () => showDrawer(false));
    showButton();
    return () => {
        if (columnWidth.matches) {
            fold(false);
        } else {
            showDrawer(true);
        }
    };
}

function resultRow(entry) {
    const row = document.createElement("li");
    row.className = entry.product;
    const link = document.createElement("a");
    link.href = entry.link;
    if (entry.letter) {
        const letterTile = document.createElement("span");
        letterTile.className = "docs-tile";
        letterTile.setAttribute("aria-hidden", "true");
        letterTile.textContent = entry.letter;
        link.append(letterTile);
    }
    const text = document.createElement("span");
    text.textContent = entry.title;
    if (entry.inside) {
        const place = document.createElement("span");
        place.className = "docs-navigator-where";
        place.textContent = entry.inside;
        text.append(place);
    }
    link.append(text);
    row.append(link);
    return row;
}

// Titles that start with the words come first, then the rest, each in the navigator's order.
function findEntries(entries, words) {
    const title = (entry) => entry.title.toLowerCase();
    const found = entries.filter((entry) => words.every((word) => title(entry).includes(word)));
    const isFirst = (entry) => title(entry).startsWith(words[0]);
    return [...found.filter(isFirst), ...found.filter((entry) => !isFirst(entry))];
}

function setUpFilter(showNavigator) {
    const field = document.querySelector(".docs-navigator-filter input");
    const list = document.querySelector(".docs-navigator-list");
    const results = document.querySelector(".docs-navigator-results");
    const status = document.querySelector(".docs-navigator-status");
    if (!field || !list || !results || !status) {
        return;
    }
    let loading = null;
    const loadEntries = () => {
        loading ??= fetch("/documentation/filter.json").then((response) => {
            if (!response.ok) {
                throw new Error(`filter.json answered ${response.status}`);
            }
            return response.json();
        });
        // A failed try is forgotten, so the next word asks again.
        loading.catch(() => {
            loading = null;
        });
        return loading;
    };
    const showMessage = (message) => {
        const row = document.createElement("li");
        row.className = "docs-navigator-empty";
        row.textContent = message;
        results.replaceChildren(row);
        status.textContent = message;
    };
    // The words the shown results answer: Return opens a result only while the field still holds them.
    let answeredWords = "";
    const showResults = async () => {
        const wanted = field.value;
        const words = wanted.toLowerCase().split(/\s+/).filter(Boolean);
        list.hidden = words.length > 0;
        results.hidden = words.length === 0;
        if (words.length === 0) {
            results.replaceChildren();
            status.textContent = "";
            return;
        }
        let entries;
        try {
            entries = await loadEntries();
        } catch {
            entries = null;
        }
        // The reader typed on while the list loaded: the later call shows its own results.
        if (field.value !== wanted) {
            return;
        }
        if (!entries) {
            showMessage("The list of pages didn't load. Type again to retry.");
            return;
        }
        const found = findEntries(entries, words);
        if (found.length === 0) {
            showMessage("No page has these words in its title.");
            return;
        }
        results.replaceChildren(...found.slice(0, resultLimit).map(resultRow));
        answeredWords = wanted;
        results.scrollTop = 0;
        status.textContent = found.length === 1 ? "1 page found" : `${found.length} pages found`;
    };
    field.addEventListener("focus", () => loadEntries().catch(() => {}));
    field.addEventListener("input", showResults);
    field.addEventListener("keydown", (event) => {
        if (event.key === "Escape" && field.value) {
            event.preventDefault();
            field.value = "";
            showResults();
        } else if (event.key === "Enter" && field.value === answeredWords) {
            results.querySelector("a")?.click();
        }
    });
    document.addEventListener("keydown", (event) => {
        const isTyping = event.target instanceof Element && event.target.closest("input, textarea, [contenteditable]");
        if (event.key !== "/" || isTyping || event.ctrlKey || event.metaKey || event.altKey) {
            return;
        }
        event.preventDefault();
        showNavigator();
        field.focus();
    });
    // The browser can bring back the words on Back; the list must agree with them.
    if (field.value) {
        showResults();
    }
}

// When top-bar.js didn't load, the page has gone back to its plain form, which this must not touch.
if (document.documentElement.classList.contains("has-script")) {
    setUpFilter(setUpNavigator());
}
