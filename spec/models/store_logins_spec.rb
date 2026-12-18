require "rails_helper"

RSpec.describe StoreLogins do
  let(:session) { {} }
  let(:logins) { described_class.new(session) }

  def store(id)
    build(:store, jumpseller_store_id: id)
  end

  it "keeps one login per store" do
    freeze_time do
      logins.add(store(1234))
      logins.add(store(5678))

      expect(logins.logged_in_at("1234")).to eq(Time.current)
      expect(logins.logged_in_at(5678)).to eq(Time.current)
      expect(logins.logged_in_at(9999)).to be_nil
    end
  end

  it "remembers which installation of the store logged in" do
    installed = store(1234)
    logins.add(installed)

    expect(logins.installation_id(1234)).to eq(installed.installation_id)
  end

  it "ignores logins saved without an installation" do
    session[described_class::SESSION_KEY] = { "1234" => Time.current.to_i }

    expect(logins.logged_in_at(1234)).to be_nil
    expect(logins.installation_id(1234)).to be_nil
  end

  it "forgets a login after an hour" do
    logins.add(store(1234))

    travel 61.minutes

    expect(logins.logged_in_at(1234)).to be_nil
  end

  it "removes one store's login and keeps the others" do
    logins.add(store(1234))
    logins.add(store(5678))

    logins.remove(1234)

    expect(logins.logged_in_at(1234)).to be_nil
    expect(logins.logged_in_at(5678)).to be_present
  end

  it "keeps the most recent logins when there are too many" do
    (1..described_class::LIMIT).each { |store_id| logins.add(store(store_id)) }
    logins.add(store(1))
    logins.add(store(99))

    expect(logins.logged_in_at(1)).to be_present
    expect(logins.logged_in_at(2)).to be_nil
    expect(session[described_class::SESSION_KEY].size).to eq(described_class::LIMIT)
  end
end
