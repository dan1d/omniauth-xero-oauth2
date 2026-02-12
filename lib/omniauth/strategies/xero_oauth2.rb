# frozen_string_literal: true

require 'omniauth-oauth2'
require 'faraday'
require 'json'

module OmniAuth
  module Strategies
    # OmniAuth strategy for Xero OAuth 2.0
    #
    # This strategy handles Xero's OAuth 2.0 flow with:
    # - Multi-tenant support (Xero organizations)
    # - OpenID Connect userinfo fetching for user details
    # - Automatic tenant discovery via the connections endpoint
    # - Proper token refresh handling
    #
    # Xero OAuth 2.0 specifics:
    # - Uses separate domains for authorize (login.xero.com) and token (identity.xero.com)
    # - Requires Basic Auth for token exchange (base64 client_id:client_secret)
    # - Multi-tenant: after auth, call /connections to get authorized tenants
    # - Access tokens expire in 30 minutes
    # - Refresh tokens expire in 60 days
    #
    # @example Basic usage with Devise
    #   config.omniauth :xero_oauth2,
    #                   ENV['XERO_CLIENT_ID'],
    #                   ENV['XERO_CLIENT_SECRET'],
    #                   scope: 'openid profile email accounting.transactions accounting.contacts accounting.settings'
    #
    class XeroOauth2 < OmniAuth::Strategies::OAuth2
      option :name, :xero_oauth2

      # Default scopes for Xero accounting access with OpenID
      option :scope, 'openid profile email accounting.transactions accounting.contacts accounting.settings'

      option :client_options, {
        site: 'https://login.xero.com',
        authorize_url: '/identity/connect/authorize',
        token_url: 'https://identity.xero.com/connect/token'
      }

      # Use the first tenant's tenantId as the unique identifier (organization-level)
      uid { tenant_id }

      info do
        {
          email: raw_info['email'],
          first_name: raw_info['given_name'],
          last_name: raw_info['family_name'],
          name: full_name,
          tenant_id: tenant_id,
          tenant_name: tenant_info['tenantName']
        }
      end

      credentials do
        hash = { 'token' => access_token.token }
        hash['refresh_token'] = access_token.refresh_token if access_token.refresh_token
        hash['expires_at'] = access_token.expires_at if access_token.expires_at
        hash['expires'] = access_token.expires?
        hash
      end

      extra do
        {
          tenant_id: tenant_id,
          tenants: tenants,
          raw_info: raw_info
        }
      end

      # Fetch user info from OpenID Connect endpoint if available
      def raw_info
        @raw_info ||= fetch_user_info
      end

      # All connected Xero tenants (organizations)
      def tenants
        @tenants ||= fetch_tenants
      end

      # Override callback_url to support custom redirect URIs
      def callback_url
        options[:redirect_uri] || (full_host + script_name + callback_path)
      end

      private

      # The Xero tenant ID (organization ID) from the first connected tenant
      def tenant_id
        tenant_info['tenantId']
      end

      # First connected tenant info
      def tenant_info
        @tenant_info ||= tenants.first || {}
      end

      # Construct full name from OpenID info
      def full_name
        name = [raw_info['given_name'], raw_info['family_name']].compact.join(' ')
        name.empty? ? nil : name
      end

      # Fetch user info from Xero OpenID Connect userinfo endpoint
      # Only available if 'openid' scope was requested
      def fetch_user_info
        return {} unless openid_scope_requested?

        response = access_token.get(userinfo_url)
        JSON.parse(response.body)
      rescue StandardError => e
        log(:error, "Failed to fetch userinfo: #{e.message}")
        {}
      end

      # Fetch connected tenants (organizations) from Xero connections endpoint
      def fetch_tenants
        response = access_token.get(connections_url)
        JSON.parse(response.body)
      rescue StandardError => e
        log(:error, "Failed to fetch tenants: #{e.message}")
        []
      end

      # Check if OpenID scopes were requested
      def openid_scope_requested?
        scope = options[:scope] || ''
        scope.split(/\s+/).include?('openid')
      end

      # Xero OpenID Connect userinfo endpoint
      def userinfo_url
        'https://identity.xero.com/connect/userinfo'
      end

      # Xero connections endpoint (returns list of authorized tenants)
      def connections_url
        'https://api.xero.com/connections'
      end
    end
  end
end
