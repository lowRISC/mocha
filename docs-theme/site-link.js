// Copyright lowRISC and contributors (COSMIC project).
// Licensed under the Apache License, Version 2.0, see LICENSE for details.
// SPDX-License-Identifier: Apache-2.0

(function () {
    var link = document.createElement('a');
    link.href = 'https://cosmic-project.lowrisc.org/';
    link.className = 'site-back-link';
    link.textContent = '← COSMIC Project';
    var box = document.querySelector('.sidebar-scrollbox');
    if (box) { box.prepend(link); }
})();
