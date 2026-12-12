require "rails_helper"

# Telas do painel e do backoffice (SDD §14.8): servidas com cabeçalhos de segurança e sem
# construções que abrem XSS. As regras de negócio ficam na API (testadas nos outros specs).
RSpec.describe "Telas: painel e backoffice", type: :request do
  PAGES = %w[/painel/index.html /backoffice/index.html].freeze
  SCRIPTS = Rails.root.glob("public/{ui,painel,backoffice}/*.js")
  HTMLS = Rails.root.glob("public/{painel,backoffice}/*.html")

  it "as duas telas são servidas" do
    PAGES.each do |path|
      get path
      expect(response).to have_http_status(:ok), path
      expect(response.body).to include("/ui/core.js")
    end
  end

  it "com CSP sem script inline, sem iframe, nosniff, sem referrer e sem cache" do
    get "/painel/index.html"
    csp = response.headers["content-security-policy"]
    expect(csp).to include("default-src 'self'", "script-src 'self'", "frame-ancestors 'none'", "object-src 'none'")
    expect(csp).not_to include("unsafe-inline", "unsafe-eval")
    expect(response.headers).to include("x-content-type-options" => "nosniff", "referrer-policy" => "no-referrer",
                                        "cache-control" => "no-store", "x-frame-options" => "DENY")
  end

  it "o JS é sintaticamente válido (node --check, quando o Node existe)" do
    node = ENV.fetch("PATH", "").split(File::PATH_SEPARATOR).map { File.join(_1, "node") }.find { File.executable?(_1) }
    skip "Node não instalado neste ambiente" unless node
    SCRIPTS.each do |file|
      out = IO.popen([ node, "--check", file.to_s ], err: [ :child, :out ], &:read)
      expect($?.success?).to be(true), "#{file.basename}: #{out}"
    end
  end

  it "o JS nunca usa innerHTML, eval, document.write nem localStorage" do
    expect(SCRIPTS.size).to eq(3)
    SCRIPTS.each do |file|
      code = file.read
      %w[innerHTML outerHTML insertAdjacentHTML document.write eval( new\ Function localStorage].each do |bad|
        expect(code).not_to include(bad), "#{file.basename} usa #{bad}"
      end
    end
  end

  it "o HTML não tem script inline, handler on*, nem estilo inline" do
    HTMLS.each do |file|
      html = file.read
      expect(html.scan(/<script(?![^>]*\bsrc=)[^>]*>/)).to be_empty, "#{file.basename} tem script inline"
      expect(html).not_to match(/\son[a-z]+=/i)
      expect(html).not_to match(/\sstyle=/i)
    end
  end

  it "token nunca vai na URL: as telas mandam só no header Authorization" do
    SCRIPTS.each do |file|
      code = file.read
      expect(code).not_to match(/[?&](token|key|otp)=/i), "#{file.basename} põe segredo na URL"
    end
    expect(Rails.root.join("public/ui/core.js").read).to include("Authorization: `Bearer")
  end
end
