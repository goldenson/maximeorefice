module Jekyll
  # Note titles are written with a leading emoji ("🇮🇹 Roma"). The emoji is split
  # off into post.data["emoji"] so the title stays clean everywhere it is read
  # (page heading, <title>, share previews, RSS), and the lists show the emoji
  # on its own, as a quiet marker (aria-hidden), like the flags on /voyages/.
  #
  # Done at build time rather than in the front matter: editing every note would
  # change their "Mis à jour le" date, which comes from git.
  class TitleEmojiGenerator < Generator
    priority :high

    LEADING_SYMBOL = /\A(\S+)\s+(.+)\z/

    def generate(site)
      site.posts.docs.each do |post|
        match = post.data["title"].to_s.match(LEADING_SYMBOL)
        next unless match && !match[1].match?(/[\p{L}\p{N}]/)

        post.data["emoji"] ||= match[1]
        post.data["title"] = match[2]
      end
    end
  end
end
