/*
  understudy.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  Behaviour shared by the site's own pages: the install box's copy button, tabbed code blocks, and
  the home page's section reveal and scroll cue. The top bar's is in top-bar.js, which the DocC pages load too.
  The motion follows the approved "Motion" boards.
  The pages work without it; it only adds these conveniences.
*/

const copiedDurationMilliseconds = 1500;
const revealMilliseconds = 400;
const revealStaggerMilliseconds = 60;
const revealStaggerLimit = 6;
const prefersReducedMotion = window.matchMedia("(prefers-reduced-motion: reduce)");

function setUpCopyButtons() {
    for (const copyButton of document.querySelectorAll("[data-copy-target]")) {
        const label = copyButton.querySelector(".us-copy-label");
        const restingLabel = label ? label.textContent : "";
        let resetTimer = 0;
        copyButton.addEventListener("click", async () => {
            // A button can name several targets, such as a line for wide screens and one for
            // phones: it copies the one on screen.
            const target = copyButton.dataset.copyTarget
                .split(" ")
                .map((targetID) => document.getElementById(targetID))
                .find((element) => element && element.getClientRects().length > 0);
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
            window.clearTimeout(resetTimer);
            resetTimer = window.setTimeout(() => {
                copyButton.classList.remove("is-copied");
                if (label) {
                    label.textContent = restingLabel;
                }
            }, copiedDurationMilliseconds);
        });
    }
}

// Puts the tab list's marker under the picked tab.
function moveTabMarker(tabList, chosenTab) {
    const marker = tabList.querySelector(".us-code-tab-marker");
    if (!marker) {
        return;
    }
    marker.style.width = `${chosenTab.offsetWidth}px`;
    marker.style.height = `${chosenTab.offsetHeight}px`;
    marker.style.transform = `translate(${chosenTab.offsetLeft}px, ${chosenTab.offsetTop}px)`;
}

function selectTab(tabList, chosenTab) {
    for (const tab of tabList.querySelectorAll('[role="tab"]')) {
        const isChosen = tab === chosenTab;
        const wasChosen = tab.getAttribute("aria-selected") === "true";
        tab.setAttribute("aria-selected", String(isChosen));
        tab.tabIndex = isChosen ? 0 : -1;
        const panel = document.getElementById(tab.getAttribute("aria-controls"));
        if (panel) {
            panel.hidden = !isChosen;
            // The code cross-fades in place; it never slides.
            if (isChosen && !wasChosen) {
                panel.classList.remove("is-entering");
                void panel.offsetWidth;
                panel.classList.add("is-entering");
            }
        }
        // Text elsewhere on the page that belongs to one tab, such as the words beside it.
        for (const companion of document.querySelectorAll(`[data-for-tab="${tab.id}"]`)) {
            companion.hidden = !isChosen;
        }
    }
    moveTabMarker(tabList, chosenTab);
}

function setUpCodeTabs() {
    for (const tabList of document.querySelectorAll('.us-code-tabs[role="tablist"]')) {
        const tabs = [...tabList.querySelectorAll('[role="tab"]')];
        const marker = document.createElement("span");
        marker.className = "us-code-tab-marker";
        marker.setAttribute("aria-hidden", "true");
        tabList.prepend(marker);
        tabList.classList.add("has-marker");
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
        // A tab can wrap onto another row when the width changes, so the marker follows it. A
        // browser without ResizeObserver keeps the marker where the last pick put it.
        if (!("ResizeObserver" in window)) {
            continue;
        }
        new ResizeObserver(() => {
            const chosenTab = tabs.find((tab) => tab.getAttribute("aria-selected") === "true");
            if (chosenTab) {
                marker.style.transition = "none";
                moveTabMarker(tabList, chosenTab);
                void marker.offsetWidth;
                marker.style.transition = "";
            }
        }).observe(tabList);
    }
}

// A home screen's content rises into place the first time 30 % of the screen is in view. With
// reduced motion, or without IntersectionObserver, the content is simply there.
function setUpSectionReveal() {
    const sections = document.querySelectorAll("[data-reveal-section]");
    if (sections.length === 0 || prefersReducedMotion.matches || !("IntersectionObserver" in window)) {
        return;
    }
    document.documentElement.classList.add("has-reveal");
    // Turning reduced motion on later shows every item where it stands, with no more moves.
    prefersReducedMotion.addEventListener("change", (event) => {
        if (event.matches) {
            document.documentElement.classList.remove("has-reveal");
        }
    });
    const observer = new IntersectionObserver(
        (entries) => {
            for (const entry of entries) {
                if (!entry.isIntersecting) {
                    continue;
                }
                observer.unobserve(entry.target);
                const items = entry.target.querySelectorAll("[data-reveal]");
                for (const [index, item] of items.entries()) {
                    const step = Math.min(index, revealStaggerLimit - 1);
                    item.style.setProperty("--us-reveal-delay", `${step * revealStaggerMilliseconds}ms`);
                    item.classList.add("is-revealed");
                    // Once it has arrived, the item drops the reveal, so its own hover moves stay quick.
                    window.setTimeout(() => {
                        item.removeAttribute("data-reveal");
                        item.style.removeProperty("--us-reveal-delay");
                    }, revealMilliseconds + step * revealStaggerMilliseconds);
                }
            }
        },
        { threshold: 0.3 },
    );
    for (const section of sections) {
        observer.observe(section);
    }
}

// The home page's scroll cue points past the first section, so it shows only when that section
// fits the window: its content can be taller on a small or short screen, or with larger text.
function setUpScrollCue() {
    const scrollCue = document.querySelector(".landing-scroll-cue");
    const firstScreen = scrollCue?.closest(".landing-screen-first");
    const topBar = document.querySelector(".us-top-bar");
    if (!firstScreen || !topBar || !("ResizeObserver" in window)) {
        return;
    }
    const placeScrollCue = () => {
        const roomForScreen = window.innerHeight - topBar.offsetHeight;
        // A pixel to spare, for heights the browser rounds.
        scrollCue.hidden = firstScreen.offsetHeight > roomForScreen + 1;
    };
    new ResizeObserver(placeScrollCue).observe(firstScreen);
    window.addEventListener("resize", placeScrollCue);
}

setUpCopyButtons();
setUpCodeTabs();
setUpSectionReveal();
setUpScrollCue();
