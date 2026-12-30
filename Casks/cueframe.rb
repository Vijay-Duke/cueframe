cask "cueframe" do
  version "0.3.1"
  sha256 "d56f08b54f7b7deca6b5547c1be32b9fd22ef1bf8a4b2be54b3c1a1774de764c"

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
