module Jekyll
  # Reading time for each post, exposed as post.data["read_minutes"].
  #
  # Counts prose only: markdown tables, fenced code, Liquid tags and HTML are
  # left out, so a note that is mostly data (e.g. the CrossFit PR tables) isn't
  # announced as a 400-minute read.
  class ReadTimeGenerator < Generator
    WORDS_PER_MINUTE = 200

    def generate(site)
      site.posts.docs.each do |post|
        post.data["read_minutes"] = minutes(post.content.to_s)
      end
    end

    private

    def minutes(markdown)
      text = markdown
        .gsub(/^```.*?^```/m, " ")    # fenced code
        .gsub(/\{%.*?%\}|\{\{.*?\}\}/m, " ") # Liquid
        .gsub(/<[^>]+>/, " ")         # HTML tags
        .lines.reject { |l| l.lstrip.start_with?("|") }.join # tables
        .gsub(/!?\[([^\]]*)\]\([^)]*\)/, '\1') # keep link text, drop URLs

      words = text.scan(/[[:alnum:]]+/).size
      [(words.to_f / WORDS_PER_MINUTE).ceil, 1].max
    end
  end
end
