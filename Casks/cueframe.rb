cask "cueframe" do
  version "0.3.0"
  sha256 "4a5575bb1e0ac73873c592b1a74fbdde67c2e9456e96c89fec5930058cd7f3a7"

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
