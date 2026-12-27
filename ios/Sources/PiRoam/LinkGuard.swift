import Foundation

// WebKit does not call the navigation or new-window delegates for target=_blank
// anchors (Pi Roam markdown links use rel=noopener) and drops mailto before
// them. Turn those clicks into top-level navigations the Swift guard handles;
// mailto goes to the host through the openExternal message handler.
enum LinkGuard {
    static let script = #"""
    (function () {
      if (window.__piroamLinkGuard) return;
      window.__piroamLinkGuard = true;
      var nativeOpen = window.open;
      function route(url) {
        try {
          var u = new URL(url, location.href);
          if (u.protocol === "mailto:" || u.protocol === "tel:") {
            window.webkit.messageHandlers.openExternal.postMessage(u.href);
            return true;
          }
          if (u.protocol !== "http:" && u.protocol !== "https:") return false;
          location.assign(u.href);
          return true;
        } catch (e) {
          return false;
        }
      }
      document.addEventListener("click", function (event) {
        if (event.defaultPrevented) return;
        var el = event.target;
        while (el && el.nodeType === 1 && el.tagName !== "A") el = el.parentElement;
        if (!el || el.tagName !== "A") return;
        var href = el.getAttribute("href");
        if (!href) return;
        var u;
        try { u = new URL(href, location.href); } catch (e) { return; }
        var blank = el.target && el.target !== "" && el.target !== "_self";
        var sameOrigin = (u.protocol === "http:" || u.protocol === "https:") && u.origin === location.origin;
        if (sameOrigin && !blank) return;
        if (u.protocol !== "http:" && u.protocol !== "https:" && u.protocol !== "mailto:" && u.protocol !== "tel:") return;
        if (route(href)) {
          event.preventDefault();
          event.stopPropagation();
        }
      }, true);
      window.open = function (url, target, features) {
        if (!url || String(url).trim() === "" || String(url).trim() === "about:blank") {
          return nativeOpen.call(window, url, target, features);
        }
        if (route(url)) return null;
        return nativeOpen.call(window, url, target, features);
      };
    })();
    """#
}
