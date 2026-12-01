defmodule Minesweeper.Repo.Migrations.AddGamesExpiresAt do
  use Ecto.Migration

  # Games that already exist expire after the default maximum duration of a
  # game (see config/config.exs).
  def up do
    alter table("games") do
      add :expires_at, :utc_datetime_usec
    end

    execute("UPDATE games SET expires_at = created_at + interval '1 hour';")

    alter table("games") do
      modify :expires_at, :utc_datetime_usec, null: false
    end

    create index(:games, [:state, :expires_at])
    create index(:games, [:state, :updated_at])
  end

  def down do
    drop index(:games, [:state, :updated_at])
    drop index(:games, [:state, :expires_at])

    alter table("games") do
      remove :expires_at
    end
  end
end
