import pathlib
d = pathlib.Path(__file__).parent
rd = lambda n: (d / n).read_text()
html = f"""<title>Command Center Workbench</title>
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700&family=JetBrains+Mono:wght@400;500;600&display=swap">
<style>
{rd('style.css')}
</style>
{rd('body.html')}
<script>
{rd('engine.js')}
</script>
<script>
{rd('app.js')}
</script>
"""
(d / 'workbench.html').write_text(html)
print('workbench.html', len(html), 'bytes')
