(function () {
  "use strict";

  const button = document.getElementById("installAppButton");
  const help = document.getElementById("installAppHelp");
  if (!button || !help) return;

  let installPrompt = null;
  window.addEventListener("beforeinstallprompt", function (event) {
    event.preventDefault();
    installPrompt = event;
  });

  window.addEventListener("appinstalled", function () {
    installPrompt = null;
    button.textContent = "App Installed";
    button.disabled = true;
  });

  button.addEventListener("click", async function () {
    if (installPrompt) {
      installPrompt.prompt();
      await installPrompt.userChoice;
      installPrompt = null;
      return;
    }
    help.showModal();
  });

  ["closeInstallAppHelp", "doneInstallAppHelp"].forEach(function (id) {
    document.getElementById(id).addEventListener("click", function () {
      help.close();
    });
  });

  if ("serviceWorker" in navigator && window.isSecureContext) {
    window.addEventListener("load", function () {
      navigator.serviceWorker.register("sw.js").catch(function (error) {
        console.warn("Town Mart app install support could not start:", error);
      });
    });
  }
})();
