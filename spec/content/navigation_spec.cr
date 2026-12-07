require "../spec_helper"

describe Plombir::Content::Navigation do
  it "walks sequentially across grouped _data/sidebar sections" do
    pages = [
      Plombir::Content::Navigation::PageRef.new("docs", "Quick Start", "/docs/quick-start/"),
      Plombir::Content::Navigation::PageRef.new("docs", "Install", "/docs/install/"),
      Plombir::Content::Navigation::PageRef.new("docs", "Podman", "/docs/podman/"),
    ]
    sidebar = [
      {
        "title" => "Getting Started",
        "items" => [
          {"title" => "Quick Start", "url" => "/docs/quick-start/"},
          {"title" => "Install", "url" => "/docs/install/"},
        ],
      } of String => (String | Array(Hash(String, String))),
      {
        "title" => "Self-Hosting",
        "items" => [
          {"title" => "Podman", "url" => "/docs/podman/"},
        ],
      } of String => (String | Array(Hash(String, String))),
    ]
    data = {"data.sidebar" => sidebar} of String => Plombir::Content::Data::Value

    nav = Plombir::Content::Navigation.build(pages, {} of String => Array(Hash(String, String)), data)

    nav["/docs/quick-start/"].prev.should be_nil
    nav["/docs/quick-start/"].next.not_nil!.url.should eq("/docs/install/")

    nav["/docs/install/"].prev.not_nil!.url.should eq("/docs/quick-start/")
    nav["/docs/install/"].next.not_nil!.url.should eq("/docs/podman/")

    nav["/docs/podman/"].prev.not_nil!.url.should eq("/docs/install/")
    nav["/docs/podman/"].next.should be_nil
  end

  it "falls back to collection order and honors prev/next overrides" do
    pages = [
      Plombir::Content::Navigation::PageRef.new("docs", "One", "/docs/one/", prev_override: false),
      Plombir::Content::Navigation::PageRef.new("docs", "Two", "/docs/two/", next_override: false),
      Plombir::Content::Navigation::PageRef.new("docs", "Three", "/docs/three/", prev_override: "/docs/one/"),
    ]
    collections = {
      "collections.docs" => [
        {"title" => "One", "url" => "/docs/one/"},
        {"title" => "Two", "url" => "/docs/two/"},
        {"title" => "Three", "url" => "/docs/three/"},
      ],
    }

    nav = Plombir::Content::Navigation.build(pages, collections)

    nav["/docs/one/"].next.not_nil!.url.should eq("/docs/two/")
    nav["/docs/two/"].prev.not_nil!.url.should eq("/docs/one/")
    nav["/docs/two/"].next.should be_nil
    nav["/docs/three/"].prev.not_nil!.url.should eq("/docs/one/")
    nav["/docs/three/"].prev.not_nil!.title.should eq("One")
  end
end
