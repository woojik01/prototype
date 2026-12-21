# Security

## XSS prevention

- Dynamic text is rendered with canvas `fillText`, not HTML. Do not introduce `innerHTML`, `outerHTML`, `insertAdjacentHTML`, `document.write`, `eval`, or `new Function` for game data.
- If DOM text rendering is added later, use `textContent` or `createTextNode`. Validate URL attributes with an explicit protocol and origin allowlist.
- JavaScript and CSS are external files. Do not add inline scripts, inline styles, or inline event handlers.
- `localStorage` JSON is size-limited and restored only through explicit, type- and range-checked fields.

## Deployment headers

Configure the web server or hosting provider to send these HTTP response headers:

```text
Content-Security-Policy: default-src 'self'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'none'; object-src 'none'; frame-src 'none'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'
X-Content-Type-Options: nosniff
```

`index.html` also contains a meta CSP for static hosting. Browsers ignore `frame-ancestors` in meta CSP, so the HTTP header is required for clickjacking protection. If the host cannot set headers, retain the meta CSP and configure `frame-ancestors 'none'` at the hosting layer when possible.
