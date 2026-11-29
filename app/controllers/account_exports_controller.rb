# Downloads everything WebhookHQ holds about the signed-in user (AccountExport) as JSON.
class AccountExportsController < ApplicationController
  def show
    export = AccountExport.new(current_user)
    no_store
    send_data JSON.pretty_generate(export.to_h), filename: export.filename, type: :json, disposition: :attachment
  end
end
