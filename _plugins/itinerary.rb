require "cgi"

module Jekyll
  # The "## Planning" table of a travel note, rendered as a day-by-day timeline
  # instead of a spreadsheet. Notes keep writing it as a markdown table:
  #
  #   | Jour | Activité            | Budget | Rando        |
  #   |------|---------------------|-------:|--------------|
  #   | 1    | Las Vegas -> Zion   | 100€   | [Trail](...) |
  #
  # - first column: the day label, second: the place/activity, "Budget": amount,
  #   any other column: extra links/notes shown under the step;
  # - consecutive days with the same place and nothing else are grouped ("2–5");
  # - a budget that is only a currency sign ("€", "$") is a placeholder: dropped;
  # - "->" becomes "→".
  module Itinerary
    HEADING = %r{<h2 id="planning">.*?</h2>\s*}m
    TABLE = %r{<table>.*?</table>}m

    def self.rewrite(html)
      html.gsub(/(#{HEADING})(#{TABLE})/o) do
        heading, table = Regexp.last_match(1), Regexp.last_match(2)
        timeline = render(table)
        timeline ? heading + timeline : heading + table
      end
    end

    def self.render(table)
      headers = cells(table[%r{<thead>.*?</thead>}m].to_s).map { |h| strip(h).downcase }
      rows = table[%r{<tbody>.*?</tbody>}m].to_s.scan(%r{<tr>(.*?)</tr>}m).map { |(tr)| cells(tr) }
      return if headers.size < 2 || rows.empty?

      budget_col = headers.index { |h| h.start_with?("budget") }
      extra_cols = (2...headers.size).to_a - [budget_col]

      steps = rows.map do |r|
        {
          day: strip(r[0]),
          place: r[1].to_s.strip.gsub("-&gt;", "→"),
          budget: (b = strip(r[budget_col].to_s) if budget_col) && b.match?(/\d/) ? b : nil,
          extras: extra_cols.filter_map { |i| v = r[i].to_s.strip; [headers[i], v] unless strip(v).empty? }
        }
      end

      group(steps).map { |s| item(s) }.join.then { |lis| %(<ol class="itinerary">#{lis}</ol>) }
    end

    # Merge consecutive days at the same place with no extras; same-budget days
    # show the daily amount once ("100€ / jour").
    def self.group(steps)
      steps.each_with_object([]) do |step, out|
        last = out.last
        if last && last[:place] == step[:place] && last[:extras].empty? && step[:extras].empty? &&
           last[:budget] == step[:budget]
          last[:to] = step[:day]
          last[:count] += 1
        else
          out << step.merge(to: nil, count: 1)
        end
      end
    end

    def self.item(s)
      day = s[:to] ? "#{s[:day]}–#{s[:to]}" : s[:day]
      budget = s[:budget] && (s[:count] > 1 ? "#{s[:budget]} / jour" : s[:budget])
      extras = s[:extras].map do |(name, value)|
        %(<span class="itinerary-extra"><span class="itinerary-extra-name">#{CGI.escapeHTML(name.capitalize)}</span> #{value}</span>)
      end.join

      place = strip(s[:place]).empty? ? %(<span class="itinerary-missing" title="Pas encore renseigné">—</span>) : s[:place]

      <<~HTML.delete("\n")
        <li class="itinerary-step">
        <span class="itinerary-day">#{CGI.escapeHTML(day)}</span>
        <span class="itinerary-body"><span class="itinerary-place">#{place}</span>#{extras}</span>
        #{budget ? %(<span class="itinerary-budget">#{CGI.escapeHTML(budget)}</span>) : ""}
        </li>
      HTML
    end

    def self.cells(tr)
      tr.scan(%r{<t[hd][^>]*>(.*?)</t[hd]>}m).map(&:first)
    end

    def self.strip(html)
      # [[:space:]] also covers the non-breaking space kramdown leaves in empty cells
      CGI.unescapeHTML(html.gsub(/<[^>]+>/, "")).gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")
    end
  end
end

Jekyll::Hooks.register :posts, :post_convert do |post|
  post.content = Jekyll::Itinerary.rewrite(post.content) if post.content.include?('id="planning"')
end
