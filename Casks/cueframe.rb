cask "cueframe" do
  version "0.4.0"
  sha256 "3bc7dce114bc4f05d55795113a12649ee8f6c69887fbc155c0ba5c6372abb9a3"

  url "https://github.com/Vijay-Duke/cueframe/releases/download/v#{version}/Cueframe-#{version}-macos-arm64.dmg"
  name "Cueframe"
  desc "Capture screen feedback, annotate moments and share selected evidence"
  homepage "https://github.com/Vijay-Duke/cueframe"

  depends_on arch: :arm64
  depends_on macos: :sequoia
  depends_on formula: "ffmpeg"

  app "Cueframe.app"
  binary "#{appdir}/Cueframe.app/Contents/MacOS/cueframe"
end
