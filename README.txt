CHART ANALYST - run it on your own PC
=====================================

1. Get a free Twelve Data API key
   https://twelvedata.com/account/api-keys
   (free plan: 8 requests a minute, 800 a day. Each analysis uses 1 request.)

2. Unzip this folder, open PowerShell in it, and run:

       powershell -ExecutionPolicy Bypass -File .\server.ps1

   (or, if Windows blocks the file: Unblock-File .\server.ps1 first)

3. Paste your key when asked. Say "y" to save it in apikey.txt so it is not
   asked again. Your browser opens at http://localhost:8787/

4. Stop the server with Ctrl+C in the PowerShell window.

Notes
- Use http://localhost:8787, not a double-clicked index.html. Live prices need the server.
  The Chart image and CSV tabs also work from a double-clicked index.html.
- The key stays on your PC. The browser only talks to localhost.
- Different port:  .\server.ps1 -Port 8788
- Key from an environment variable instead:  $env:TWELVEDATA_KEY = "your-key"
- Works in Windows PowerShell 5.1 and PowerShell 7. No other software needed.
- Claude commentary and the Alpha Vantage backup from the claude.ai version are not
  in this local build. Everything else is.

Educational technical analysis only, not financial advice.
