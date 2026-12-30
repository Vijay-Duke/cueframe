cask "cueframe" do
  version "0.4.1"
  sha256 "1fc8e55f24a77b1e514af6d4381134f485a0b723898f74c71b1fe3112853328a"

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
