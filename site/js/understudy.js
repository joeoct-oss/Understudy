/*
  understudy.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  Behaviour shared by every page: the phone menu, the install box's copy button, tabbed code
  blocks and the scheme buttons that switch a page between day and night.
  The pages work without it; it only adds these conveniences.
*/

const copiedDurationMilliseconds = 2000;

function setUpCopyButtons() {
    for (const copyButton of document.querySelectorAll("[data-copy-target]")) {
        const label = copyButton.querySelector(".us-copy-label");
        const restingLabel = label ? label.textContent : "";
        copyButton.addEventListener("click", async () => {
            const target = document.getElementById(copyButton.dataset.copyTarget);
            if (!target || !navigator.clipboard) {
                return;
            }
            try {
                await navigator.clipboard.writeText(target.textContent.trim());
            } catch {
                return;
            }
            copyButton.classList.add("is-copied");
            if (label) {
                label.textContent = "Copied";
            }
            window.setTimeout(() => {
                copyButton.classList.remove("is-copied");
                if (label) {
                    label.textContent = restingLabel;
                }
            }, copiedDurationMilliseconds);
        });
    }
}

function selectTab(tabList, chosenTab) {
    for (const tab of tabList.querySelectorAll('[role="tab"]')) {
        const isChosen = tab === chosenTab;
        tab.setAttribute("aria-selected", String(isChosen));
        tab.tabIndex = isChosen ? 0 : -1;
        const panel = document.getElementById(tab.getAttribute("aria-controls"));
        if (panel) {
            panel.hidden = !isChosen;
        }
        // Text elsewhere on the page that belongs to one tab, such as the words beside it.
        for (const companion of document.querySelectorAll(`[data-for-tab="${tab.id}"]`)) {
            companion.hidden = !isChosen;
        }
    }
}

function setUpCodeTabs() {
    for (const tabList of document.querySelectorAll('.us-code-tabs[role="tablist"]')) {
        const tabs = [...tabList.querySelectorAll('[role="tab"]')];
        // The page shows every panel, so it reads without the script; the script hides the rest.
        const shownTab = tabs.find((tab) => tab.getAttribute("aria-selected") === "true") ?? tabs[0];
        if (shownTab) {
            selectTab(tabList, shownTab);
        }
        for (const tab of tabs) {
            tab.addEventListener("click", () => selectTab(tabList, tab));
            tab.addEventListener("keydown", (event) => {
                const step = { ArrowRight: 1, ArrowLeft: -1 }[event.key];
                if (!step) {
                    return;
                }
                event.preventDefault();
                const nextTab = tabs[(tabs.indexOf(tab) + step + tabs.length) % tabs.length];
                selectTab(tabList, nextTab);
                nextTab.focus();
            });
        }
    }
}

function setUpMenuButtons() {
    for (const menuButton of document.querySelectorAll(".us-menu-button")) {
        const topBar = menuButton.closest(".us-top-bar");
        if (!topBar) {
            continue;
        }
        // The links stay in view until the menu works, so the page reads without the script.
        topBar.classList.add("has-menu");
        const showMenu = (isOpen) => {
            topBar.classList.toggle("is-menu-open", isOpen);
            menuButton.setAttribute("aria-expanded", String(isOpen));
            menuButton.setAttribute("aria-label", isOpen ? "Close the menu" : "Open the menu");
        };
        menuButton.addEventListener("click", () => {
            showMenu(!topBar.classList.contains("is-menu-open"));
        });
        // A link to a part of this page closes the menu, so the part isn't hidden under it.
        for (const menuLink of topBar.querySelectorAll(".us-main-nav a")) {
            menuLink.addEventListener("click", () => showMenu(false));
        }
    }
}

function setUpSchemeButtons() {
    const schemeButtons = document.querySelectorAll("[data-theme-choice]");
    for (const schemeButton of schemeButtons) {
        schemeButton.addEventListener("click", () => {
            document.documentElement.dataset.theme = schemeButton.dataset.themeChoice;
            for (const otherButton of schemeButtons) {
                otherButton.setAttribute("aria-pressed", String(otherButton === schemeButton));
            }
        });
    }
}

setUpMenuButtons();
setUpCopyButtons();
setUpCodeTabs();
setUpSchemeButtons();
