# Splits a shell command into simple commands, one per output line, with words
# separated by \037. Quotes are resolved, so text inside a quoted argument (a
# commit message, say) stays one word and is never mistaken for a command.
# Heredoc bodies become one extra word. Newlines inside a word become \036.
{ s = s (NR > 1 ? "\n" : "") $0 }

function word() { if (has) { line = line (line == "" ? "" : "\037") w; w = ""; has = 0 } }
function flush_cmd() { word(); if (line != "") print line; line = "" }
function add(ch) { w = w (ch == "\n" ? "\036" : ch); has = 1 }

# i is at the newline that ends the heredoc's first line; consume the bodies.
function heredocs(    k, e, l, t, body) {
  for (k = 1; k <= nd; k++) {
    body = ""
    while (i <= n) {
      e = index(substr(s, i + 1), "\n")
      l = e ? substr(s, i + 1, e - 1) : substr(s, i + 1)
      i = e ? i + e : n + 1
      t = l; sub(/^\t+/, "", t)
      if (t == delim[k]) break
      body = body l "\036"
    }
    word(); w = body; has = 1; word()
  }
  nd = 0
}

END {
  n = length(s); q = ""
  for (i = 1; i <= n; i++) {
    c = substr(s, i, 1); nx = substr(s, i + 1, 1)
    if (q == "'") { if (c == "'") q = ""; else add(c); continue }
    if (q == "\"") {
      if (c == "\"") q = ""
      else if (c == "\\" && index("\"\\$`", nx) && nx != "") { add(nx); i++ }
      else if (c == "\\" && nx == "\n") i++
      else add(c)
      continue
    }
    if (c == "'" || c == "\"") { q = c; has = 1; continue }
    if (c == "\\") { if (nx != "\n") add(nx); i++; continue }
    if (c == "#" && !has) {
      while (i < n && substr(s, i + 1, 1) != "\n") i++
      continue
    }
    if (c == "<" && nx == "<") {
      if (substr(s, i + 2, 1) == "<") { word(); i += 2; continue }  # here-string
      word(); r = substr(s, i + 2)
      if (match(r, /^-?[ \t]*['"\\]?[A-Za-z0-9_.-]+['"]?/)) {
        d = substr(r, 1, RLENGTH); i += 1 + RLENGTH
        sub(/^-?[ \t]*/, "", d); gsub(/['"\\]/, "", d)
        delim[++nd] = d
      }
      continue
    }
    if (c == "\n" && nd) { heredocs(); flush_cmd(); continue }
    if (c == "&" && (nx == ">" || substr(s, i - 1, 1) == ">")) { add(c); continue }
    if (index(";&|()`\n", c)) { flush_cmd(); continue }
    if (c == " " || c == "\t") { word(); continue }
    add(c)
  }
  flush_cmd()
}
