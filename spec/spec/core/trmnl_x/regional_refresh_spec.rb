# frozen_string_literal: true

RSpec.describe "TRMNL X regional refresh", env: "TRMNL_X", if: ENV["TRMNL_TEST_LOCAL_NAVIGATION"] == "1" do
  fixture(:shipped) { TrmnlX::ShippedX.new }
  fixture(:dev) { TrmnlX::ProvisionedX.new(shipped) }

  before { dev.reset }

  it "keeps sixteen gray levels, skips identical pixels and separates distant edits until cleanup" do
    w = 1872
    h = 1404
    m = dev.mock
    urls = 3.times.map do |variant|
      level = lambda do |x, y|
        if x == 36 && y == 40 && variant >= 1
          15
        elsif x == w - 40 && y == h - 60 && variant == 2
          0
        else
          (x * 16).div(w)
        end
      end
      m.set_file("/img/gray#{variant}.png", "image/png", TrmnlSim::Images.png_image(level, w, h, bits: 4))
    end
    dev.boot_asleep do |s|
      s.wait_for_deep_sleep
      # Distinct names force downloads even when the pixels match. The first native image establishes a baseline.
      [0, 0, 1, 0, 2, 0, 2, 0, 2, 0].each_with_index do |variant, i|
        m.display = { image_url: urls.fetch(variant), filename: "regional-test-#{1000 + i}", refresh_rate: 300 }
        c = s.status["console_total"]
        m.next_request("/img/gray#{variant}.png", timeout: 45) { s.wake }
        s.wait(state: "deep_sleep", timeout: 45, settle_ms: 300)
        log = s.console(c).join("\n")
        case i
        when 0
          rows = Screen.gray_rows(s.screenshot)
          shades = 16.times.map { |v| rows[200][(v * w).div(16) + 10] }
          expect(shades.uniq.size).to eq(16)
          expect(shades).to eq(shades.sort)
        when 1 then expect(log).to include("4-bit refresh skipped: frame unchanged")
        when 2, 3 then expect(log).to include("regions=1, changed=1, count=#{i - 1}/7")
        when 4..8 then expect(log).to include("regions=2, changed=2, count=#{i - 1}/7")
        else
          expect(log).to include("fullUpdate clear mode")
          expect(log).not_to include("regional 4-bit refresh: regions=")
        end
      end
    end
  end
end
