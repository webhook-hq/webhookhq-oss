# Emails are written with a <style> block in layouts/mailer.html.erb; Premailer copies those
# rules onto each element when the email is sent, since many mail apps ignore <style>. Rules it
# can't inline (the dark mode media query) stay in the <style> block. Every email has its own
# text template, so Premailer doesn't generate one.
Premailer::Rails.config.merge!(generate_text_part: false, remove_ids: true, adapter: :nokogiri)
