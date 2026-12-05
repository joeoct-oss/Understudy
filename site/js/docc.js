/*
  docc.js
  Understudy website

  Created by Yousef Mohamed youseef.elserwey@gmail.com.
  Copyright © 2026 Yousef Mohamed. MIT License.

  Names the module of the DocC page on <html> as data-module, read from the address, so
  docc.css can give each module its product colour, and marks a module's own page with
  data-module-page, which keeps the dark intro band. DocC changes pages without reloading, so
  both are set again on each change of address.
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
