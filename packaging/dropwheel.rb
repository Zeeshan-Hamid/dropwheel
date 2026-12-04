class Dropwheel < Formula
  desc "Menu-bar drop wheel that converts files and tidies folders, with undo"
  homepage "https://github.com/Zeeshan-Hamid/dropwheel"
  url "https://github.com/Zeeshan-Hamid/dropwheel.git", tag: "v1.0.0"
  license "MIT"
  head "https://github.com/Zeeshan-Hamid/dropwheel.git", branch: "main"

  depends_on xcode: ["26.0", :build]
  depends_on arch: :arm64
  depends_on macos: :tahoe

  def install
    ENV["DEST"] = prefix.to_s
    ENV["SWIFT_FLAGS"] = "--disable-sandbox" # Homebrew already sandboxes the build
    system "./build.sh"
    (bin/"dropwheel").write <<~SH
      #!/bin/sh
      exec /usr/bin/open "#{opt_prefix}/Tidy.app"
    SH
  end

  def caveats
    <<~EOS
      Start it with:  dropwheel
      To show it in your Applications folder:
        mkdir -p ~/Applications && ln -sfn #{opt_prefix}/Tidy.app ~/Applications/Tidy.app
    EOS
  end

  test do
    system "codesign", "--verify", prefix/"Tidy.app"
  end
end
