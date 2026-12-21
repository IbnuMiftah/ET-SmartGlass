# Glasses camera stills

Join the camera’s Wi-Fi or the agreed local network, then launch the app with
`--dart-define=GLASSES_SNAPSHOT_URL=<local snapshot URL>`. Use the camera’s
confirmed local IPv4 address and capture path. Numeric private, link-local and
loopback addresses are supported. The hardware team still needs to confirm the
address discovery method and the exact URL.

The client issues one GET per capture with cache bypass headers. It rejects
redirects and non-200 responses, bounds data to 5 MB and validates JPEG, PNG or
WebP image bytes before returning a temporary file. The app drops the previous
preview or selection before requesting another still. Each successful request
gives the caller a new file for preview, Describe, Ask or Read.

Android debug builds permit local cleartext HTTP. Release builds retain HTTPS
requirements and require a trusted certificate for the camera URL. The phone’s
camera and gallery remain selectable independently.

Bench verification needs two visibly different scenes, observed response
format and resolution, capture latency, Wi-Fi loss and successful recovery.
Camera hardware performance is pending bench verification.

## Android Wi-Fi and discovery

Open **Camera → Configure camera Wi-Fi → Find camera on Wi-Fi**. Open Android
Wi-Fi settings from that screen and choose the camera's network or join the
shared network yourself. Come back and enter the DNS-SD TCP service type
advertised by the fixture and its snapshot path. Search, choose the intended
advertisement and review the resolved URL. The selection fills the camera
field only. Apply the device settings when ready. For hardware without DNS-SD
advertisements, enter the confirmed local camera URL manually.

The phone uses DNS-SD discovery and requires a local IPv4 result. Android
routes only the snapshot HTTP request over a Wi-Fi network with a route to
the camera address, preserving the default network for AI and other traffic.
Whether cellular internet stays usable while joined to a local-only network
depends on the phone and OS. This flow does not ask for an SSID password.
Target SDK 36 uses the existing setup. Revisit Android’s
`ACCESS_LOCAL_NETWORK` runtime permission before targeting SDK 37.

Wi-Fi availability and confirmed camera response appear separately. After
a confirmed capture, a lost connection produces one supplementary spoken
notice. Rejoin Wi-Fi and capture a still to confirm recovery. Verify HTTPS
with a trusted certificate for release and local cleartext in debug only.

The still decoder rejects animated images and frames with either axis above
8192 pixels or more than 16 million pixels overall, before full-size
preview. Requests and decoded formats retain the existing 5 MB transfer
limit.
