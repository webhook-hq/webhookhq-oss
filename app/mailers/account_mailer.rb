# Account and organization notices. Called after the records are gone, so they take plain values.
class AccountMailer < ApplicationMailer
  def deleted
    @name = params[:name]
    mail to: params[:email], subject: "Your WebhookHQ account was deleted"
  end

  def organization_deleted
    @name, @organization, @deleted_by = params.values_at(:name, :organization, :deleted_by)
    mail to: params[:email], subject: "#{@organization} was deleted from WebhookHQ"
  end
end
