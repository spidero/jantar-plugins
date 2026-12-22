local h = ...

-- Rows as a table: label -> text.
local function rows_of(p, path, size)
  local out = {}
  for _, r in ipairs(p.details(path, { name = path:match("[^/]*$"), size = size or #h.files[path], mtime = 1 }) or {}) do
    out[r[1]] = r[2]
  end
  return out
end

h.lang = "pl"
local p = h.load()

-- A self-signed P-256 certificate valid from 2024 to 2099 (openssl req -x509).
h.files_from("/c/test.pem", "test.pem")
h.files_from("/c/test.der", "test.der")
local pem = rows_of(p, "/c/test.pem")
-- The days left change every day: checked by their form.
local left = pem["Ważny do"]
h.eq(left:match("^2099%-12%-31 %(zostało %d+ dni%)$") ~= nil, true, "the days left: " .. left)
pem["Ważny do"] = nil
h.eq(pem, {
  ["Dla"] = "example.test (Jantar Test)",
  ["Klucz"] = "ECDSA P-256",
  ["Nazwy"] = "example.test, www.example.test",
  ["Urząd certyfikacji"] = "tak",
  ["Ważny od"] = "2024-01-01",
  ["Wystawca"] = "podpisany sam przez siebie",
}, "PEM certificate")
local der = rows_of(p, "/c/test.der")
der["Ważny do"] = nil
h.eq(der, pem, "the same certificate as DER")
h.files["/c/key.pem"] = "-----BEGIN PRIVATE KEY-----\nAAAA\n-----END PRIVATE KEY-----\n"
h.eq(rows_of(p, "/c/key.pem"), { ["Rodzaj"] = "klucz prywatny" }, "a private key: its kind only")
