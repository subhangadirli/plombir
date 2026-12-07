require "../spec_helper"

private def strip_highlights(html : String) : String
  html
    .gsub(/<span class="hl-[a-z]+">/, "")
    .gsub("</span>", "")
    .gsub("&quot;", "\"")
    .gsub("&gt;", ">")
    .gsub("&lt;", "<")
    .gsub("&amp;", "&")
end

describe Plombir::Markdown::Highlighter do
  it "highlights shell commands with keywords, vars, flags, strings, and comments" do
    code = "export PORT=3000 # listen\npodman run --rm -p \"$PORT:3000\" omicron"
    html = Plombir::Markdown::Highlighter.highlight(code, "bash")

    html.should contain(%(<span class="hl-k">export</span>))
    html.should contain(%(<span class="hl-c"># listen</span>))
    html.should contain(%(<span class="hl-v">--rm</span>))
    html.should contain(%(<span class="hl-s">&quot;$PORT:3000&quot;</span>))
    strip_highlights(html).should eq(code)
  end

  it "highlights yaml keys, strings, booleans, numbers, and comments" do
    code = "services:\n  app:\n    image: \"omicron:latest\"\n    restart: true\n    replicas: 2 # count"
    html = Plombir::Markdown::Highlighter.highlight(code, "yaml")

    html.should contain(%(<span class="hl-p">services</span>:))
    html.should contain(%(<span class="hl-s">&quot;omicron:latest&quot;</span>))
    html.should contain(%(<span class="hl-n">true</span>))
    html.should contain(%(<span class="hl-n">2</span>))
    html.should contain(%(<span class="hl-c"># count</span>))
    strip_highlights(html).should eq(code)
  end

  it "highlights json, toml/env, dockerfile, and nginx" do
    samples = {
      "json"       => %({"name": "plombir", "count": 42, "ok": true}),
      "toml"       => "[server]\nhost = \"0.0.0.0\"\nport = 8080 # http",
      "env"        => "export DATABASE_URL=\"postgres://localhost/app\"\nDEBUG=false",
      "dockerfile" => "# base\nFROM alpine:3.20\nRUN apk add --no-cache curl\nEXPOSE 8080",
      "nginx"      => "server {\n  listen 443;\n  proxy_pass http://127.0.0.1:3000;\n  add_header X-Host $host;\n}",
      "caddy"      => "docs.omicron.blog {\n  encode gzip\n  reverse_proxy 127.0.0.1:8080\n  # proxy\n}",
      "systemd"    => "[Unit]\nDescription=Omicron\n[Service]\nExecStart=/usr/local/bin/omicron",
      "http"       => "POST /api/v1/posts HTTP/1.1\nAuthorization: Bearer tok\n\n{\"title\": \"Hi\"}",
    }

    samples.each do |lang, code|
      html = Plombir::Markdown::Highlighter.highlight(code, lang)
      html.should contain("<span class=\"hl-")
      strip_highlights(html).should eq(code)
    end
  end

  it "highlights crystal, typescript, html, css, sql, and diff losslessly" do
    samples = {
      "crystal" => "module App\n  def run(n : Int32)\n    puts \"hi\" # ok\n  end\nend",
      "ts"      => "// greet\nexport const greet = (name: string): number => 1;",
      "html"    => "<!-- note --><a href=\"/docs/\" class=\"nav\">Docs</a>",
      "css"     => "/* theme */\n:root { color: #ff00aa; padding: 1rem; }",
      "sql"     => "-- query\nSELECT id, name FROM users WHERE active = TRUE LIMIT 10;",
      "diff"    => "@@ -1,2 +1,2 @@\n-old line\n+new line\n context",
    }

    samples.each do |lang, code|
      html = Plombir::Markdown::Highlighter.highlight(code, lang)
      html.should contain("<span class=\"hl-")
      strip_highlights(html).should eq(code)
    end
  end

  it "escapes HTML and passes unknown languages through safely" do
    code = "<script>alert(\"x & y\")</script>"
    html = Plombir::Markdown::Highlighter.highlight(code, "unknownlang")

    html.should eq("&lt;script&gt;alert(&quot;x &amp; y&quot;)&lt;/script&gt;")
    Plombir::Markdown::Highlighter.supported?("unknownlang").should be_false
    Plombir::Markdown::Highlighter.supported?("YAML").should be_true
  end
end
