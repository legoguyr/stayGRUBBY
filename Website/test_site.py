"""Public-output and canonical-policy regression checks; no live services."""
from html.parser import HTMLParser
from pathlib import Path
import json
import re
import tempfile
import unittest
from urllib.parse import urlparse

from build import build, POLICY, LOGO, BRAND_FILES, distribution_url, app_store_id
import home

DISTRIBUTION = __import__("json").loads((Path(__file__).parent / "distribution.json").read_text())["url"]


def png_size(path):
    data = Path(path).read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n"
    return int.from_bytes(data[16:20], "big"), int.from_bytes(data[20:24], "big")


class Document(HTMLParser):
    def __init__(self, text):
        super().__init__()
        self.tags = []
        self.article_text = []
        self.in_policy = False
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        self.tags.append((tag, attrs))
        if tag == "article" and attrs.get("class") == "policy":
            self.in_policy = True

    def handle_endtag(self, tag):
        if tag == "article":
            self.in_policy = False

    def handle_data(self, data):
        if self.in_policy:
            self.article_text.append(data)


class SiteTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.output = Path(self.temp.name)
        build(self.output)

    def test_worker_deployment_remains_static_without_backend_or_dns_bindings(self):
        import json
        config = json.loads((Path(__file__).parent / 'wrangler.jsonc').read_text())
        self.assertEqual(config['name'], 'staygrubby')
        self.assertEqual(config['assets']['directory'], './public')
        self.assertEqual(config['assets']['run_worker_first'], ['/', '/@*', '/%40*', '/p/*', '/r/*', '/preview/*', '/kitchen', '/beta', '/privacy', '/support', '/community-guidelines', '/.well-known/apple-app-site-association', '/apple-app-site-association'])
        self.assertEqual(config['main'],'link-worker.mjs')
        self.assertEqual(config['assets']['binding'],'ASSETS')
        self.assertEqual(config['assets']['html_handling'], 'none')
        self.assertFalse(config['workers_dev'])
        self.assertFalse(config['preview_urls'])
        self.assertTrue(set(config).isdisjoint({'routes', 'route', 'vars', 'kv_namespaces', 'r2_buckets', 'd1_databases', 'services', 'analytics_engine_datasets'}))

    def test_publish_directory_is_an_exact_public_allowlist(self):
        present = {"assets/media/" + s["file"] for s in home.slots().values() if s["present"]}
        self.assertEqual({str(p.relative_to(self.output)) for p in self.output.rglob("*") if p.is_file()},
            {"index.html", "privacy.html", "support.html", "404.html", "community-guidelines.html", "assets/site.css", "assets/wordmark.png", "_headers", "kitchen.html", "_redirects", ".well-known/apple-app-site-association"}
            | {"assets/brand/" + name for name in BRAND_FILES} | present)
        # The Worker fallbacks keep /assets/wordmark.png: the official artwork's optimized derivative on the same canvas.
        self.assertEqual(png_size(self.output / "assets/wordmark.png"), png_size(LOGO))
        self.assertLess((self.output / "assets/wordmark.png").stat().st_size, 80_000)
        total = sum(p.stat().st_size for p in self.output.rglob("*") if p.is_file() and p.name != "privacy.html")
        self.assertLess(total, 1_000_000)

    def test_policy_is_rendered_from_the_complete_canonical_document(self):
        doc = Document((self.output / "privacy.html").read_text())
        canonical = POLICY.read_text()
        import re
        expected = re.sub(r"\[([^\]]+)\]\([^)]+\)", r"\1", canonical)
        expected = expected.replace("**", "").replace("#", "")
        self.assertEqual(" ".join("".join(doc.article_text).split()), " ".join(expected.split()))
        self.assertIn("January 1, 2027", " ".join(doc.article_text))

    def test_build_refuses_unexpected_files_in_publish_directory(self):
        (self.output / "internal-notes.md").write_text("Synthetic internal fixture")
        with self.assertRaises(ValueError):
            build(self.output)

    def test_links_assets_and_semantic_accessibility(self):
        for name in ["index.html", "privacy.html", "support.html", "404.html", "community-guidelines.html"]:
            doc = Document((self.output / name).read_text())
            self.assertEqual(sum(tag == "h1" for tag, _ in doc.tags), 1)
            self.assertIn(("html", {"lang": "en"}), doc.tags)
            self.assertTrue(any(tag == "main" and attrs.get("id") == "main" for tag, attrs in doc.tags))
            self.assertFalse(any(tag in {"script", "iframe", "form"} for tag, _ in doc.tags))
            for tag, attrs in doc.tags:
                if tag == "img":
                    self.assertTrue(attrs.get("alt"))
                for key in ["href", "src"]:
                    value = attrs.get(key, "")
                    if not value or value.startswith("#"):
                        continue
                    url = urlparse(value)
                    if url.scheme == "mailto":
                        self.assertIn(url.path, ["privacy@staygrubby.com", "support@staygrubby.com"])
                    elif url.scheme:
                        self.assertEqual(url.scheme, "https")
                        if name == "index.html" and value == DISTRIBUTION:
                            continue
                        if url.netloc != "staygrubby.com":
                            self.assertEqual(name, "privacy.html")
                            self.assertEqual(key, "href")
                            self.assertIn(value, ["https://ai.google.dev/gemini-api/terms", "https://policies.google.com/privacy", "https://www.youtube.com/t/terms", "https://www.tiktok.com/legal/privacy-policy", "https://privacycenter.instagram.com/policy"])
                        else:
                            self.assertEqual(url.netloc, "staygrubby.com")
                    elif value == "/beta":
                        self.assertEqual(name, "index.html")
                    else:
                        path = "index.html" if value == "/" else value.lstrip("/")
                        if "." not in Path(path).name:
                            path += ".html"
                        self.assertTrue((self.output / path).is_file(), value)

    def test_homepage_download_ctas_come_from_distribution_config(self):
        html = (self.output / "index.html").read_text()
        self.assertEqual(DISTRIBUTION, "https://apps.apple.com/us/app/staygrubby/id6822883725")  # live since January 1, 2027
        self.assertEqual(html.count(f'<a class="store-badge" href="{DISTRIBUTION}">'), 1)
        self.assertEqual(html.count(f'<a class="button" href="{DISTRIBUTION}">Download on the App Store</a>'), 1)
        self.assertIn(f'<a class="pill-button" href="{DISTRIBUTION}">Get the app</a>', html)
        self.assertEqual(home.cta(distribution_url(DISTRIBUTION)), (DISTRIBUTION, "Download on the App Store", "Free for iPhone"))
        invite = "https://testflight.apple.com/join/EXAMPLE1"
        self.assertEqual(home.cta(distribution_url(invite)), (invite, "Join the Beta", "iPhone beta · via Apple TestFlight"))
        self.assertEqual(home.cta(None), ("/beta", "Join the Beta", "iPhone beta"))

    def test_app_store_launch_flip_removes_every_beta_mention(self):
        """An App Store URL in distribution.json is the whole launch switch; a TestFlight invite shows no Apple badge."""
        store = "https://apps.apple.com/us/app/staygrubby/id1234567890"
        self.assertEqual(app_store_id(store), "1234567890")
        invite = "https://testflight.apple.com/join/EXAMPLE1"
        self.assertIsNone(app_store_id(invite))
        with self.assertRaises(ValueError):
            distribution_url("https://apps.apple.com/us/app/stay_grubby!/id1")  # the Worker would reject this slug
        with tempfile.TemporaryDirectory() as out:
            build(Path(out), store)
            index = (Path(out) / "index.html").read_text()
            # Apple's rules: one badge per layout, outside every animation, with the trademark credit.
            self.assertEqual(index.count("app-store-badge.svg"), 1)
            hero = index[index.index('<section class="hero"'):index.index('<section class="how"')]
            self.assertIn(f'<a class="store-badge" href="{store}"><img src="/assets/brand/app-store-badge.svg" '
                          'alt="Download on the App Store" width="120" height="40"></a>', hero)
            self.assertNotIn("reveal", hero)
            self.assertEqual(index.count(f'<a class="button" href="{store}">Download on the App Store</a>'), 1)
            self.assertIn(f'<a class="pill-button" href="{store}">Get the app</a>', index)
            self.assertIn("App Store is a service mark of Apple Inc.", index[index.index('<footer'):])
            self.assertEqual((Path(out) / "assets/brand/app-store-badge.svg").read_bytes(),
                             (Path(__file__).parent / "media/brand/app-store-badge.svg").read_bytes())
            self.assertIn('<meta name="apple-itunes-app" content="app-id=1234567890">', index)
            for page_file in Path(out).glob("*.html"):
                text = page_file.read_text().lower()
                self.assertNotIn("testflight", text, page_file.name)
                self.assertNotIn("join the beta", text, page_file.name)
                self.assertNotIn("iphone beta", text, page_file.name)
        with tempfile.TemporaryDirectory() as out:
            build(Path(out), invite)
            beta = (Path(out) / "index.html").read_text()
            self.assertNotIn("apple-itunes-app", beta)
            self.assertNotIn("app-store-badge", beta)
            self.assertNotIn("Apple Inc.", beta)

    def test_homepage_sections_and_honest_media_fallbacks(self):
        html = (self.output / "index.html").read_text()
        for section in ['id="hero-title"', 'id="how-title"', 'id="features-title"', 'id="download-title"']:
            self.assertIn(section, html)
        # Privacy, Community Guidelines and Support stay in the footer; Join/Download stays in the header.
        footer = html[html.index('<footer'):]
        for link in ['href="/privacy"', 'href="/community-guidelines"', 'href="/support"']:
            self.assertIn(link, footer)
        self.assertIn('class="pill-button"', html[html.index('<header'):html.index('</header>')])
        for verb in ["Cook what your <em>friends cook.</em>", "Cook it.", "Rank it.", "Save it.", "Pass it.", "#stayGRUBBY", "Grub Rank", "Recipes",
                     "The Pass", "Make My Version", "Which tastes better?", "Tag a Sous Chef", "get the credit",
                     "Share the Recipe", "Whose is better?", "Post your score"]:
            self.assertIn(verb, html)
        # Food Bible folded into Grub Rank (December 16, 2026); the site must not advertise the retired tab.
        self.assertNotIn("Food Bible", html)
        for spec in home.slots().values():
            self.assertEqual(spec["present"], f'/assets/media/{spec["file"]}' in html, spec["name"])
        # Missing screenshots fall back to labelled tutorial example cards, never an invented screen.
        examples = html.count('class="card example')
        slots = home.slots()
        hero_card = not slots["hero-screen"]["present"]
        self.assertEqual(examples, hero_card + sum(not slots[s]["present"] for s in ["rank-screen", "pass-screen", "recipe-screen"]))
        # The note names exactly the rows whose app screen is still drawn (December 30, 2026).
        if examples:
            note = html[html.index('class="illustration-note"'):]
            note = note[:note.index("</p>")]
            for shot, _, _, _, name, *_ in home.FEATURES:
                self.assertEqual(name in note.split(". The other")[0], not slots[shot]["present"], name)
        # A few owner Dish photos, each used once as a small rounded snapshot.
        for spec in home.slots().values():
            if spec["kind"] == "photo":
                self.assertEqual(html.count(f'src="/assets/media/{spec["file"]}"'), int(spec["present"]), spec["name"])
        self.assertEqual(html.count('aria-label="Illustrative example'), examples)
        # One page-level note instead of a caption per card (owner direction, December 11, 2026).
        self.assertNotIn('<figcaption>Illustrative preview</figcaption>', html)
        self.assertEqual(html.count('class="illustration-note"'), 1 if examples else 0)
        self.assertNotIn('<script', html)

    def test_stay_grubby_lines_never_alter_the_brand_tag(self):
        # #stayGRUBBY lines (owner direction, December 18, 2026): static lines that always land on the exact brand tag,
        # all drawn from the shared Marketing/stay-grubby-lines.json. No rolling tickers (owner removed them).
        lines = json.loads((home.ROOT / "Marketing/stay-grubby-lines.json").read_text())
        self.assertEqual(lines["tag"], "#stayGRUBBY")
        for line in lines["short"] + lines["problem"] + lines["feature"] + [d["lead"] + d["dish"] for d in lines["dish"]]:
            self.assertNotIn("#", line)
        html = (self.output / "index.html").read_text()
        css = (self.output / "assets/site.css").read_text()
        self.assertNotIn("stay-band", html + css)
        rendered = re.findall(r'<span class="stay">(.*?) <b class="brand-tag">#stayGRUBBY</b>(?: (.*?))?</span>', html)
        self.assertGreaterEqual(len(rendered), 10)
        for lead, dish in rendered:
            if dish:
                self.assertIn({"lead": lead, "dish": dish}, lines["dish"])
            else:
                self.assertIn(lead, lines["short"] + lines["problem"] + lines["feature"])
        # Feature lines over food suggestions (owner, December 29, 2026).
        self.assertIn('<span class="stay">Cooked with a friend? Tag a Sous Chef. <b class="brand-tag">#stayGRUBBY</b></span>', html)
        self.assertIn('<span class="stay">Fridge empty? Time to <b class="brand-tag">#stayGRUBBY</b></span>', html)
        # The brand never changes: no #stay___ variant on any page.
        for name in ["index.html", "support.html", "404.html", "privacy.html", "community-guidelines.html", "kitchen.html"]:
            page = (self.output / name).read_text()
            self.assertEqual(re.findall(r"#stay(?!GRUBBY)\w", page.replace("<b>", "").replace("</b>", "")), [], name)
        # The red Download box keeps its rotating lead-in; screen readers hear the first line only.
        for lead in home.STAY_ROTATION:
            self.assertIn(lead, lines["short"] + lines["problem"] + lines["feature"])
            self.assertLessEqual(len(lead), 22)
        self.assertIn(f'<span class="visually-hidden">{home.STAY_ROTATION[0]} #stayGRUBBY</span>', html)
        # style-src 'self': no inline styles anywhere.
        self.assertNotIn('style="', html)
        # The rotation lives only inside the opt-in motion block.
        motion = css[css.index("@media (prefers-reduced-motion: no-preference)"):css.index("@media (prefers-reduced-motion: reduce)")]
        duration = f"stay-word {len(home.STAY_ROTATION) * 2.5:g}s"
        self.assertIn(duration, motion)
        self.assertNotIn(duration, css.replace(motion, ""))
        self.assertEqual(motion.count(".rotor span:nth-child"), len(home.STAY_ROTATION) - 1)
        self.assertIn("Lost? Still", (self.output / "404.html").read_text())
        self.assertIn("Wash up later.", html[html.index("<footer"):])

    def test_supplied_media_slot_is_published_and_allowlisted(self):
        import json, shutil
        with tempfile.TemporaryDirectory() as media_dir, tempfile.TemporaryDirectory() as out:
            media = Path(media_dir)
            manifest = json.loads((home.MEDIA / "media.json").read_text())
            (media / "media.json").write_text(json.dumps(manifest))
            (media / "rank-screen.jpg").write_bytes(b"synthetic fixture")
            original, home.MEDIA = home.MEDIA, media
            try:
                build(Path(out))
            finally:
                home.MEDIA = original
            page_html = (Path(out) / "index.html").read_text()
            self.assertTrue((Path(out) / "assets/media/rank-screen.jpg").is_file())
            self.assertIn(f'<img src="/assets/media/rank-screen.jpg" width="590" height="1279" alt="{home.slots()['rank-screen']['alt']}" loading="lazy"', page_html)
            for spec in manifest["slots"]:
                if spec["kind"] == "photo":
                    spec["alt"] = ""
                    (media / "media.json").write_text(json.dumps(manifest))
                    (media / spec["file"]).write_bytes(b"fixture without alt text")
                    with self.assertRaises(ValueError):
                        home.MEDIA = media
                        try:
                            home.slots()
                        finally:
                            home.MEDIA = original
                    break

    def test_profile_landing_and_association_are_static_and_private(self):
        import json
        association = json.loads((self.output / '.well-known/apple-app-site-association').read_text())
        self.assertEqual(association['applinks']['details'][0]['appIDs'], ['5DSB36G7LZ.com.guyrettig.StayGrubby'])
        self.assertEqual((self.output / '_redirects').read_text(), '')
        landing = (self.output / 'kitchen.html').read_text()
        for forbidden in ['supabase', '<script', '<form', 'testflight.apple.com/join/', 'apps.apple.com']:
            self.assertNotIn(forbidden, landing)
        self.assertIn('after sign-in and privacy checks', landing)
        # Store-neutral, so it stays correct before and after the App Store launch.
        self.assertIn('<a href="/">Get the app</a>', landing)
        self.assertNotIn('beta', landing.lower())
        self.assertIn('name="robots" content="noindex,nofollow"', landing)
        self.assertEqual(distribution_url('https://testflight.apple.com/join/EXAMPLE1'), 'https://testflight.apple.com/join/EXAMPLE1')
        for bad in ['http://testflight.apple.com/join/A', 'https://testflight.apple.com.evil/join/A', 'https://user@testflight.apple.com/join/A', 'javascript:bad', 'https://example.com']:
            with self.assertRaises(ValueError): distribution_url(bad)

    def test_security_headers_and_no_remote_dependencies(self):
        headers = (self.output / "_headers").read_text()
        for directive in ["default-src 'none'", "style-src 'self'", "img-src 'self'",
                          "frame-ancestors 'none'", "form-action 'none'", "base-uri 'none'",
                          "X-Content-Type-Options: nosniff", "Referrer-Policy: no-referrer"]:
            self.assertIn(directive, headers)
        css = (self.output / "assets/site.css").read_text()
        for prohibited in ["@import", "url(", "@font-face"]:
            self.assertNotIn(prohibited, css)
        self.assertIn(":focus-visible", css)
        self.assertIn("min-width: 641px", css)
        self.assertIn("#f10607", css)
        self.assertNotIn("#ff2d1f", css)
        # Scroll motion is CSS-only, opt-in and disabled under Reduce Motion; no script-src is needed.
        self.assertIn("@media (prefers-reduced-motion: no-preference)", css)
        self.assertIn("@media (prefers-reduced-motion: reduce)", css)
        self.assertNotIn("script-src", headers)


if __name__ == "__main__":
    unittest.main()
