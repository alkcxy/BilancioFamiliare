# Generates a synthetic bank statement PDF with INVENTED data for local import tests.
# Account names are read from the local database (the output file stays in tmp/,
# which is gitignored: never commit generated PDFs, they may embed local data).
#
# Run inside the Docker stack:
#   docker compose exec web bin/rails runner script/generate_synthetic_statement_pdf.rb
# Output: tmp/synthetic-statement.pdf

MERCHANTS = [
  "ESEMPIO MARKET SRL", "UTENZA ESEMPIO SPA", "PAGAMENTO ESEMPIO 123",
  "BONIFICO A FORNITORE ESEMPIO", "ACCREDITO STIPENDIO ESEMPIO",
  "COMMISSIONE ESEMPIO", "RIMBORSO ESEMPIO", "ABBONAMENTO ESEMPIO"
].freeze

accounts = Account.order(:name).pluck(:name)
raise "nessun conto nel DB: genera prima dei conti di prova" if accounts.empty?

statement_account = accounts.first
other_accounts = accounts.drop(1)

rows = [["Riporto saldo precedente", "", "1.000,00 EUR"]]
(1..24).each do |day|
  date = format("%02d.12.2026", day)
  rows << [MERCHANTS[day % MERCHANTS.length], date, format("-%d,%02d EUR", 10 + day, day % 100)]
  rows << [MERCHANTS[(day + 3) % MERCHANTS.length], date, format("%d,%02d EUR", 100 + day, (day * 7) % 100)] if day.even?
  next unless other_accounts.any? && (day % 4).zero?

  other = other_accounts[(day / 4) % other_accounts.length]
  rows << ["A #{other}", date, format("-%d,00 EUR", 50 + day)]
  rows << ["DA #{other}", date, format("%d,00 EUR", 60 + day)]
end
rows << ["Saldo finale", "", "2.345,67 EUR"]

def pdf_escape(s)
  s.gsub("\\", "\\\\").gsub("(", "\\(").gsub(")", "\\)")
end

pages = rows.each_slice(20).to_a
objects = {}
objects[1] = "<< /Type /Catalog /Pages 2 0 R >>"
kids = []
font_num = 3 + (pages.length * 2)
page_num = 3
pages.each do |page_rows|
  content_num = page_num + 1
  kids << "#{page_num} 0 R"
  stream = +"BT /F1 9 Tf 50 800 Td 16 TL\n"
  stream << "(Estratto conto ESEMPIO - conto #{pdf_escape(statement_account)} - periodo 01.12.2026 - 24.12.2026) Tj T*\n"
  stream << "(Descrizione                              Data        Importo) Tj T*\n"
  page_rows.each do |desc, date, amount|
    line = format("%-42s %-12s %s", desc, date, amount)
    stream << "(#{pdf_escape(line)}) Tj T*\n"
  end
  stream << "ET"
  objects[page_num] = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] " \
                      "/Resources << /Font << /F1 #{font_num} 0 R >> >> /Contents #{content_num} 0 R >>"
  objects[content_num] = "<< /Length #{stream.bytesize} >>\nstream\n#{stream}\nendstream"
  page_num += 2
end
objects[2] = "<< /Type /Pages /Kids [#{kids.join(' ')}] /Count #{pages.length} >>"
objects[font_num] = "<< /Type /Font /Subtype /Type1 /BaseFont /Courier >>"

out = +"%PDF-1.4\n"
offsets = {}
objects.keys.sort.each do |num|
  offsets[num] = out.bytesize
  out << "#{num} 0 obj\n#{objects[num]}\nendobj\n"
end
xref_pos = out.bytesize
out << "xref\n0 #{objects.size + 1}\n0000000000 65535 f \n"
objects.keys.sort.each { |n| out << format("%010d 00000 n \n", offsets[n]) }
out << "trailer\n<< /Size #{objects.size + 1} /Root 1 0 R >>\nstartxref\n#{xref_pos}\n%%EOF\n"

File.binwrite(Rails.root.join("tmp/synthetic-statement.pdf"), out)
puts "PDF sintetico generato: #{pages.length} pagine, #{rows.length} righe, conto statement=#{statement_account}"
