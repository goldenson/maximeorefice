require 'yaml'
require 'date'
require 'fileutils'

task :generate_cover_name do
  puts '📚 Generating cover name ...'

  image = Dir["assets/images/covers/1.jpg"].first
  raise "Image must be called 1.jpg" if image.nil?

  books = YAML::load_file(File.join('_data/books.yml'), permitted_classes: [Date])
  title = books.first['title']
  cover_name = title.gsub("\'","-").split.map(&:downcase).join("-")

  image = Dir["assets/images/covers/1.jpg"].first
  File.rename(image, "assets/images/covers/#{cover_name}.jpg")

  puts "✅ #{image} has been renamed to assets/images/covers/#{cover_name}.jpg"
  Rake::Task[:thumbs].invoke
end

# Resized WebP copies of the photos, served by the `thumb` filter / _plugins/thumbs.rb.
# Needs ImageMagick locally (brew install imagemagick). Only (re)builds missing or outdated thumbs.
#   covers -> 240px (shown at 64–96px), posts -> 480/800px (cards, srcset) and 1600px (articles)
task :thumbs do
  jobs = {
    "assets/images/covers" => [240],
    "assets/images/posts" => [480, 800, 1600]
  }
  count = 0

  jobs.each do |dir, widths|
    Dir["#{dir}/*.{jpg,jpeg,png,JPG,JPEG,PNG}"].each do |src|
      widths.each do |width|
        out = src.sub("assets/images/", "assets/images/thumbs/#{width}/").sub(/\.[^.]+\z/, ".webp")
        next if File.exist?(out) && File.mtime(out) >= File.mtime(src)

        FileUtils.mkdir_p(File.dirname(out))
        # "W>" only shrinks, never upscales small originals
        if system("magick", src, "-auto-orient", "-resize", "#{width}>", "-strip", "-quality", "78", out, err: File::NULL)
          count += 1
        else
          warn "⚠️  skipped #{src} (unreadable): the site falls back to the original"
        end
      end
    end
  end

  puts "🖼  #{count} thumb(s) generated"
end
