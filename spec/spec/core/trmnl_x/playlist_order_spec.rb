# frozen_string_literal: true

# The TRMNL X's playlist order: the NVS list of cached images ("playlist_order"). Each download
# updates it (update_playlist_order in src/filesystem.cpp): a new version of a plugin keeps its
# place, a new plugin goes in after the image shown before it. Shared helpers:
# spec/support/touchbar.rb.

RSpec.describe "TRMNL X playlist order", env: "TRMNL_X" do
  fixture(:shipped) { TrmnlX::ShippedX.new }
  fixture(:dev) { TrmnlX::ProvisionedX.new(shipped) }

  describe "PlaylistOrder" do
    include_context "provisioned X"

    # The cache file of image `name` without its timestamp: the 14 chars that identify the
    # plugin (MockTrmnl#stamp, filesystem_fix_filename).
    def plugin(name) = "/#{dev.mock.filenames.fetch(name)[0, 13]}"

    # playlist_order, by plugin.
    def order(s) = s.preferences.fetch("playlist_order").split("|").map { _1[0, 14] }

    # Serve a new version of image `name` (its timestamp one second on, so it isn't cached),
    # wake the device to download and show it, and wait for it to be back asleep.
    def show_new(s, name)
      m = dev.mock
      m.filenames[name] = m.filenames.fetch(name).sub(/\d+\z/) { (_1.to_i + 1).to_s }
      m.display = { image: name, refresh_rate: 300 }
      n = m.cursor
      s.wake
      m.wait_for_request("/images/#{name}.png", after: n, timeout: 15)
      s.wait(state: "deep_sleep", timeout: 15, settle_ms: 500)
    end

    # The X with "1" and "2" cached, then a new version of "1" and a new plugin "3" shown after
    # it; yields the simulator and the expected screens.
    def three_images
      boot_two_images do |s, one, two|
        three = set_digits(dev.mock, "three", "3")
        expect(order(s)).to eq([plugin("one"), plugin("two")])
        show_new(s, "one")
        expect(order(s)).to eq([plugin("one"), plugin("two")])
        show_new(s, "three")
        yield s, one, two, three
      end
    end

    it "a new plugin goes after the image shown before it" do
      three_images do |s, _one, _two, three|
        expect(order(s)).to eq([plugin("one"), plugin("three"), plugin("two")])
        expect(s).to show_image(three, tolerance: 64, max_ratio: 0)
        expect(s.preferences["browse_path"]).to start_with(plugin("three"))
      end
    end

    if ENV["TRMNL_TEST_LOCAL_NAVIGATION"] == "1"
      it "keeps the dashboard and timer after a touchbar interrupt with no gesture" do
        boot_two_images do |s, _one, two|
          last = dev.mock.next_request("/api/display", timeout: 30) { s.wake }
          s.wait_for_deep_sleep
          count = Integer(last.headers.fetch("Diagnostics")[/no_gesture_wakes=(\d+)/, 1])
          before_wake = s.status
          requests = dev.mock.count("/api/display")
          since = before_wake.fetch("console_total")
          s.set_faults(touch_bar: "reset")
          s.wait(console: /GPIO wakeup detected/, since:, timeout: 15)
          s.wait(state: "deep_sleep", timeout: 30, settle_ms: 300)
          after_wake = s.status
          expect(after_wake["wake_at_s"]).to be_within(1).of(before_wake["wake_at_s"])
          expect(after_wake["display_refreshes"]).to eq(before_wake["display_refreshes"])
          expect(dev.mock.count("/api/display")).to eq(requests)
          expect(s.console(since).join("\n")).not_to match(/Waited for serial|Display TRMNL logo start/)
          expect(s).to show_image(two, tolerance: 64, max_ratio: 0)

          request = dev.mock.next_request("/api/display", timeout: 30) { s.wake }
          expect(request).to have_header("Update-Source", "timer")
          expect(request.headers.fetch("Diagnostics")).to include("no_gesture_wakes=#{count + 1},")
          s.wait_for_deep_sleep
        end
      end

      it "sleeps on schedule with the left pad still held, without going online" do
        boot_two_images do |s, one|
          before = s.status
          n = dev.mock.cursor
          since = before.fetch("console_total")
          s.touch_down("left")
          s.wait(console: /Showing cached screen/, since:, timeout: 15)
          asleep = s.wait(state: "deep_sleep", timeout: 30, settle_ms: 500)["status"]
          expect(asleep["wake_at_s"]).to be_within(1).of(before["wake_at_s"])
          expect(s.console(since).join("\n")).not_to match(/Waited for serial|Staying awake|Display TRMNL logo start/)
          expect(dev.mock.paths.drop(n)).to be_empty
          expect(s).to show_image(one, tolerance: 64, max_ratio: 0)
        ensure
          s.touch_up("left")
        end
      end

      it "center tap and Next Screen show the cached image and preserve the deadline offline" do
        boot_two_images do |s, one, two|
          before = s.status
          since = before.fetch("console_total")
          n = dev.mock.cursor
          expect(s).to show_image(two, tolerance: 64, max_ratio: 0)
          TrmnlX.next_screen(s)
          s.wait(console: /Showing cached screen/, since:, timeout: 20)
          st = s.wait_for_deep_sleep(timeout: 30, settle_ms: 500)
          expect(st["wake_at_s"]).to be_within(1).of(before["wake_at_s"])
          expect(dev.mock.paths.drop(n)).to be_empty
          expect(s).to show_image(one, tolerance: 64, max_ratio: 0)
          req = dev.mock.next_request("/api/display", timeout: 20) { s.wake }
          expect(req).to have_header("Update-Source", "timer")
          s.wait_for_deep_sleep
        end
      end

      it "browses cached screens locally and keeps the scheduled refresh" do
        boot_two_images do |s, one, two|
          requests = dev.mock.count("/api/display")
          touch_and_sleep(s, "left", 150, /Showing cached screen/)
          expect(s).to show_image(one, tolerance: 64, max_ratio: 0)
          touch_and_sleep(s, "right", 150, /Showing cached screen/)
          expect(s).to show_image(two, tolerance: 64, max_ratio: 0)
          expect(dev.mock.count("/api/display")).to eq(requests)

          request = dev.mock.next_request("/api/display", timeout: 30) { s.wake }
          expect(request).to have_header("Update-Source", "timer")
          s.wait_for_deep_sleep
        end
      end
    end
  end
end
