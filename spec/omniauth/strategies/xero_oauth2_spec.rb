# frozen_string_literal: true

require 'spec_helper'

RSpec.describe OmniAuth::Strategies::XeroOauth2 do
  include Rack::Test::Methods

  let(:app) do
    Rack::Builder.new do
      use OmniAuth::Test::PhonySession
      use OmniAuth::Strategies::XeroOauth2, 'client_id', 'client_secret' # rubocop:disable RSpec/DescribedClass
      run ->(env) { [200, { 'Content-Type' => 'text/plain' }, [env.key?('omniauth.auth').to_s]] }
    end.to_app
  end

  let(:strategy) { described_class.new(app, 'client_id', 'client_secret') }

  describe 'client options' do
    subject(:client_options) { strategy.options.client_options }

    it 'has correct site' do
      expect(client_options[:site]).to eq('https://login.xero.com')
    end

    it 'has correct authorize_url' do
      expect(client_options[:authorize_url]).to eq('/identity/connect/authorize')
    end

    it 'has correct token_url' do
      expect(client_options[:token_url]).to eq('https://identity.xero.com/connect/token')
    end
  end

  describe 'default options' do
    it 'has correct name' do
      expect(strategy.options.name).to eq(:xero_oauth2)
    end

    it 'has default scope' do
      expect(strategy.options.scope).to eq(
        'openid profile email accounting.transactions accounting.contacts accounting.settings'
      )
    end
  end

  describe '#callback_url' do
    context 'with custom redirect_uri' do
      let(:strategy) do
        described_class.new(app, 'client_id', 'client_secret',
                            redirect_uri: 'https://custom.example.com/callback')
      end

      it 'uses the custom redirect_uri' do
        expect(strategy.callback_url).to eq('https://custom.example.com/callback')
      end
    end

    context 'without custom redirect_uri' do
      before do
        allow(strategy).to receive_messages(full_host: 'https://example.com', script_name: '',
                                            callback_path: '/auth/xero_oauth2/callback')
      end

      it 'builds callback URL from host and path' do
        expect(strategy.callback_url).to eq('https://example.com/auth/xero_oauth2/callback')
      end
    end
  end

  describe 'credentials' do
    let(:access_token) do
      double(
        token: 'access_token_value',
        refresh_token: 'refresh_token_value',
        expires_at: 1_704_067_200,
        expires?: true
      )
    end

    before do
      allow(strategy).to receive(:access_token).and_return(access_token)
    end

    it 'includes token' do
      expect(strategy.credentials['token']).to eq('access_token_value')
    end

    it 'includes refresh_token' do
      expect(strategy.credentials['refresh_token']).to eq('refresh_token_value')
    end

    it 'includes expires_at' do
      expect(strategy.credentials['expires_at']).to eq(1_704_067_200)
    end

    it 'includes expires flag' do
      expect(strategy.credentials['expires']).to be true
    end

    context 'when refresh_token is nil' do
      let(:access_token) do
        double(
          token: 'access_token_value',
          refresh_token: nil,
          expires_at: 1_704_067_200,
          expires?: true
        )
      end

      it 'does not include refresh_token key' do
        expect(strategy.credentials).not_to have_key('refresh_token')
      end
    end

    context 'when expires_at is nil' do
      let(:access_token) do
        double(
          token: 'access_token_value',
          refresh_token: 'refresh_token_value',
          expires_at: nil,
          expires?: false
        )
      end

      it 'does not include expires_at key' do
        expect(strategy.credentials).not_to have_key('expires_at')
      end

      it 'sets expires to false' do
        expect(strategy.credentials['expires']).to be false
      end
    end
  end

  describe 'info' do
    let(:raw_info) do
      {
        'email' => 'user@example.com',
        'given_name' => 'John',
        'family_name' => 'Doe'
      }
    end

    let(:tenants_response) do
      [
        {
          'id' => 'connection-uuid',
          'tenantId' => 'tenant-uuid-123',
          'tenantType' => 'ORGANISATION',
          'tenantName' => 'My Company'
        }
      ]
    end

    before do
      allow(strategy).to receive_messages(raw_info: raw_info, tenants: tenants_response)
    end

    it 'includes email' do
      expect(strategy.info[:email]).to eq('user@example.com')
    end

    it 'includes first_name' do
      expect(strategy.info[:first_name]).to eq('John')
    end

    it 'includes last_name' do
      expect(strategy.info[:last_name]).to eq('Doe')
    end

    it 'includes full name' do
      expect(strategy.info[:name]).to eq('John Doe')
    end

    it 'includes tenant_id' do
      expect(strategy.info[:tenant_id]).to eq('tenant-uuid-123')
    end

    it 'includes tenant_name' do
      expect(strategy.info[:tenant_name]).to eq('My Company')
    end

    context 'when only given_name is present' do
      let(:raw_info) { { 'given_name' => 'John' } }

      it 'returns just the first name' do
        expect(strategy.info[:name]).to eq('John')
      end
    end

    context 'when only family_name is present' do
      let(:raw_info) { { 'family_name' => 'Doe' } }

      it 'returns just the last name' do
        expect(strategy.info[:name]).to eq('Doe')
      end
    end

    context 'when neither name is present' do
      let(:raw_info) { { 'email' => 'user@example.com' } }

      it 'returns nil for name' do
        expect(strategy.info[:name]).to be_nil
      end
    end
  end

  describe 'uid' do
    let(:tenants_response) do
      [
        {
          'id' => 'connection-uuid',
          'tenantId' => 'tenant-uuid-123',
          'tenantType' => 'ORGANISATION',
          'tenantName' => 'My Company'
        }
      ]
    end

    before do
      allow(strategy).to receive(:tenants).and_return(tenants_response)
    end

    it 'uses tenantId as uid' do
      expect(strategy.uid).to eq('tenant-uuid-123')
    end

    context 'when no tenants are connected' do
      before do
        allow(strategy).to receive(:tenants).and_return([])
      end

      it 'returns nil' do
        expect(strategy.uid).to be_nil
      end
    end
  end

  describe 'extra' do
    let(:raw_info) { { 'email' => 'user@example.com' } }
    let(:tenants_response) do
      [
        {
          'id' => 'connection-uuid',
          'tenantId' => 'tenant-uuid-123',
          'tenantType' => 'ORGANISATION',
          'tenantName' => 'My Company'
        }
      ]
    end

    before do
      allow(strategy).to receive_messages(raw_info: raw_info, tenants: tenants_response)
    end

    it 'includes tenant_id' do
      expect(strategy.extra[:tenant_id]).to eq('tenant-uuid-123')
    end

    it 'includes tenants list' do
      expect(strategy.extra[:tenants]).to eq(tenants_response)
    end

    it 'includes raw_info' do
      expect(strategy.extra[:raw_info]).to eq(raw_info)
    end
  end

  describe '#raw_info' do
    let(:userinfo_response) do
      {
        'sub' => 'user-uuid',
        'email' => 'user@example.com',
        'given_name' => 'John',
        'family_name' => 'Doe',
        'xero_userid' => 'user-uuid'
      }
    end

    context 'when openid scope is requested' do
      let(:access_token) { double }
      let(:response) { double(body: userinfo_response.to_json) }

      before do
        allow(strategy).to receive(:access_token).and_return(access_token)
        allow(access_token).to receive(:get).and_return(response)
      end

      it 'fetches user info from userinfo endpoint' do
        expect(access_token).to receive(:get).with('https://identity.xero.com/connect/userinfo')
        strategy.raw_info
      end

      it 'returns parsed user info' do
        expect(strategy.raw_info).to eq(userinfo_response)
      end

      it 'caches the result' do
        expect(access_token).to receive(:get).once.and_return(response)
        strategy.raw_info
        strategy.raw_info
      end
    end

    context 'when openid scope is not requested' do
      let(:strategy) do
        described_class.new(app, 'client_id', 'client_secret',
                            scope: 'accounting.transactions')
      end

      it 'returns empty hash' do
        expect(strategy.raw_info).to eq({})
      end
    end

    context 'when userinfo fetch fails' do
      let(:access_token) { double }

      before do
        allow(strategy).to receive(:access_token).and_return(access_token)
        allow(access_token).to receive(:get).and_raise(StandardError.new('Network error'))
        allow(strategy).to receive(:log)
      end

      it 'returns empty hash' do
        expect(strategy.raw_info).to eq({})
      end

      it 'logs the error' do
        expect(strategy).to receive(:log).with(:error, 'Failed to fetch userinfo: Network error')
        strategy.raw_info
      end
    end
  end

  describe '#tenants' do
    let(:tenants_response) do
      [
        {
          'id' => 'conn-1',
          'tenantId' => 'tenant-1',
          'tenantType' => 'ORGANISATION',
          'tenantName' => 'Company One'
        },
        {
          'id' => 'conn-2',
          'tenantId' => 'tenant-2',
          'tenantType' => 'ORGANISATION',
          'tenantName' => 'Company Two'
        }
      ]
    end

    context 'when connections endpoint succeeds' do
      let(:access_token) { double }
      let(:response) { double(body: tenants_response.to_json) }

      before do
        allow(strategy).to receive(:access_token).and_return(access_token)
        allow(access_token).to receive(:get).and_return(response)
      end

      it 'fetches tenants from connections endpoint' do
        expect(access_token).to receive(:get).with('https://api.xero.com/connections')
        strategy.tenants
      end

      it 'returns all connected tenants' do
        expect(strategy.tenants.length).to eq(2)
      end

      it 'includes tenant details' do
        expect(strategy.tenants.first['tenantName']).to eq('Company One')
      end

      it 'caches the result' do
        expect(access_token).to receive(:get).once.and_return(response)
        strategy.tenants
        strategy.tenants
      end
    end

    context 'when connections endpoint fails' do
      let(:access_token) { double }

      before do
        allow(strategy).to receive(:access_token).and_return(access_token)
        allow(access_token).to receive(:get).and_raise(StandardError.new('Connection error'))
        allow(strategy).to receive(:log)
      end

      it 'returns empty array' do
        expect(strategy.tenants).to eq([])
      end

      it 'logs the error' do
        expect(strategy).to receive(:log).with(:error, 'Failed to fetch tenants: Connection error')
        strategy.tenants
      end
    end
  end

  describe '#openid_scope_requested?' do
    context 'when scope includes openid' do
      let(:strategy) do
        described_class.new(app, 'client_id', 'client_secret',
                            scope: 'openid accounting.transactions')
      end

      it 'returns true' do
        expect(strategy.send(:openid_scope_requested?)).to be true
      end
    end

    context 'when scope does not include openid' do
      let(:strategy) do
        described_class.new(app, 'client_id', 'client_secret',
                            scope: 'accounting.transactions')
      end

      it 'returns false' do
        expect(strategy.send(:openid_scope_requested?)).to be false
      end
    end

    context 'when scope is nil' do
      let(:strategy) do
        s = described_class.new(app, 'client_id', 'client_secret')
        allow(s.options).to receive(:[]).with(:scope).and_return(nil)
        s
      end

      it 'returns false' do
        expect(strategy.send(:openid_scope_requested?)).to be false
      end
    end

    context 'when openid is part of another scope name' do
      let(:strategy) do
        described_class.new(app, 'client_id', 'client_secret',
                            scope: 'accounting.transactions openidconnect')
      end

      it 'returns false (exact match required)' do
        expect(strategy.send(:openid_scope_requested?)).to be false
      end
    end
  end
end
