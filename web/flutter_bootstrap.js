{{flutter_js}}
{{flutter_build_config}}

_flutter.loader.load({
  onEntrypointLoaded: async function (engineInitializer) {
    const appRunner = await engineInitializer.initializeEngine();
    await appRunner.runApp();
    const loader = document.getElementById('kh-loader');
    if (loader) {
      loader.classList.add('done');
      setTimeout(() => loader.remove(), 400);
    }
  },
});
