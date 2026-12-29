cask "cueframe" do
  version "0.2.1"
  sha256 "c26b3c9636705d7b9e06f752fd7ed387177b906e4f19f32041bdacbb28f910fd"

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
