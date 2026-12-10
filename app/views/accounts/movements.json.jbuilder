json.account do
  json.partial! 'accounts/account', account: @account
end
json.movements do
  json.array! @movements do |m|
    json.kind m[:kind]
    json.id m[:id]
    json.date m[:date]
    json.amount m[:amount]
    json.sign m[:sign]
    json.note m[:note]
    json.type_name m[:type_name] if m[:kind] == 'operation'
  end
end
