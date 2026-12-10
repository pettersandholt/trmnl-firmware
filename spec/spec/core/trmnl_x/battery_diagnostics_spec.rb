# frozen_string_literal: true

RSpec.describe "TRMNL X battery diagnostics", env: "TRMNL_X", if: ENV["TRMNL_TEST_LOCAL_NAVIGATION"] == "1" do
  fixture(:shipped) { TrmnlX::ShippedX.new }
  fixture(:dev) { TrmnlX::ProvisionedX.new(shipped, ssid: TrmnlX::SSID_24) }

  it "reports a failed time sync at the next ordinary check-in" do
    dev.reset
    dev.boot_asleep do |s|
      s.wait_for_deep_sleep
      fetch = lambda do
        r = dev.mock.next_request("/api/display", timeout: 60) { s.wake }
        s.wait_for_deep_sleep
        Integer(r.headers.fetch("Diagnostics")[/time_sync_failures=(\d+)/, 1])
      end
      before = fetch.call
      s.set_preference("last_sync", "u32", 0)
      s.set_net_faults(dns: "servfail")
      expect(fetch.call).to eq(before + 1)
    end
  end
end
