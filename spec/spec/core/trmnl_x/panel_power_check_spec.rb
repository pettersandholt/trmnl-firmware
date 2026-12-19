# frozen_string_literal: true

# src/panel_power_check.cpp: up to 30 panel power-ups, FAIL at the first one over 60 s to power good
# or when the tries pass 3 minutes in all. Runs only on a power-on near TRMNL_QA, not on the factory first boot.

RSpec.describe "TRMNL X panel power check", env: "TRMNL_X" do
  fixture(:shipped) { TrmnlX::ShippedX.new }
  fixture(:dev) { TrmnlX::ProvisionedX.new(shipped) }

  let(:networks) { [{ ssid: TrmnlX::SSID_24 }, { ssid: TrmnlX::SSID_5, channel: 36 }, { ssid: "TRMNL_QA" }] }

  if ENV["TRMNL_TEST_LOCAL_NAVIGATION"] == "1"
    # Our pinned driver waits for PWRGOOD when drawing the factory modem splash.
    # The permanent fault below requires upstream's power timeout. Exercise recovery
    # after a delayed signal here, before bootEarly() has armed the awake limit.
    it "continues factory setup after panel power returns, without running the QA check" do
      TrmnlX.sim(erase: true, faults: { panel_busy_stuck: true }) do |s|
        s.wait_for_console(/FastEPD full update/, timeout: 30)
        expect(s.pass(2)["display_refreshes"]).to eq(0)
        s.clear_faults
        s.wait_for_console(/Entering shipment mode light sleep loop/, timeout: 90)
        expect(s.status["boot_count"]).to eq(1)
        expect(s.console(0).join("\n")).not_to match(/\[PANEL\]|Panel power check/)
      end
    end

    it "checks in normally near the QA network with the regional driver" do
      dev.reset
      dev.boot(networks:) do |s|
        dev.mock.wait_for_request("/api/display", timeout: 60)
        s.wait_for_deep_sleep(timeout: 60)
        expect(s.console(0).join("\n")).not_to match(/Scanning for network: TRMNL_QA|Panel power check/)
      end
    end
  else
    it "does not run on the factory first boot, so a unit whose panel never powers up still ships" do
      TrmnlX.sim(erase: true, faults: { panel_busy_stuck: true }) do |s|
        s.wait_for_console(/Waiting for USB plug-off to enter shipment mode/, timeout: 300)
        expect(s.console(0).join("\n")).not_to match(/\[PANEL\]|Panel power check/)
      end
    end

    it "fails a unit whose panel powers up on every try, but too slowly to finish in 3 minutes" do
      dev.reset
      dev.boot(networks:, faults: { panel_power_good_delay_ms: 10_000 }) do |s|
        expect(s.wait_for_console(/Panel power check (PASS|FAIL)/, timeout: 600)).to include("FAIL")
      end
    end

    it "runs on a reset near the TRMNL_QA network, sleeps with the result on screen, then checks in on its timer" do
      dev.reset
      dev.boot(networks:) do |s|
        s.wait_for_console(/Panel power check PASS  slowest \d+ ms, 0 of 30 tries timed out/, timeout: 300)
        asleep = s.wait_for_deep_sleep(timeout: 60)
        expect(dev.mock.paths).not_to include("/api/display")
        expect(asleep["wake_at_s"]).to be_within(15).of(asleep["sim_time_s"] + 300), "no timer wake armed"
        request = dev.mock.next_request("/api/display", timeout: 60) { s.wake }
        expect(request).to have_header("Update-Source", "timer")
      end
    end

    it "does not run on the restart after an update near the TRMNL_QA network" do
      dev.reset
      firmware = dev.mock.set_file("/firmware.bin", "application/octet-stream",
                                   File.binread(File.join(TrmnlX.build, "firmware.bin")))
      dev.mock.display_queue = [{ image: "default", refresh_rate: 300, update_firmware: true, firmware_url: firmware }]
      dev.boot_asleep(networks:) do |s|
        s.wait_for_deep_sleep(timeout: 60)
        s.wake
        s.wait_for_console(/Modem OTA successful/, timeout: 60)
        dev.mock.next_request("/api/display", timeout: 60)
        expect(s.console(0).join("\n")).not_to match(/Scanning for network: TRMNL_QA/)
      end
    end
  end
end
