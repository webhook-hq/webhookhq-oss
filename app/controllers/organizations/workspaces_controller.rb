module Organizations
  class WorkspacesController < ApplicationController
    include OrganizationScoped
    # Every member sees the workspaces; owners and admins create, change and delete them.
    before_action :require_manager, except: :index
    before_action :set_workspace, only: %i[edit update destroy]

    def index
      @workspaces = current_organization.workspaces.includes(:endpoints)
    end

    def new
      @workspace = current_organization.workspaces.build
    end

    def create
      @workspace = current_organization.workspaces.build(workspace_params)
      if @workspace.save
        redirect_to organization_workspace_url(organization_slug: current_organization, workspace_slug: @workspace), notice: "Workspace created."
      else
        render :new, status: :unprocessable_content
      end
    end

    def edit; end

    def update
      if @workspace.update(workspace_params)
        redirect_to edit_organization_settings_workspace_url(organization_slug: current_organization, slug: @workspace), notice: "Workspace saved."
      else
        render :edit, status: :unprocessable_content
      end
    end

    def destroy
      if current_organization.workspaces.many?
        @workspace.destroy!
        redirect_to organization_settings_workspaces_url(organization_slug: current_organization), notice: "Workspace deleted.", status: :see_other
      else
        redirect_to organization_settings_workspaces_url(organization_slug: current_organization), alert: "An organization needs at least one workspace.", status: :see_other
      end
    end

    private

    def set_workspace
      @workspace = current_organization.workspaces.find_by!(slug: params[:slug])
    end

    def workspace_params = params.expect(workspace: %i[name slug])
  end
end
