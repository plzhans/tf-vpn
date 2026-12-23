import os
from typing import Annotated, Optional

import typer

from hvpn_admin.commands import peer
from hvpn_admin.settings import RequiredError, Settings, load_dotenv

app = typer.Typer(help="hvpn admin", no_args_is_help=True)
app.add_typer(peer.app, name="peer")


@app.callback()
def common(
    ctx: typer.Context,
    profile: Annotated[Optional[str], typer.Option(help="AWS profile (default: AWS_PROFILE, then the AWS credential chain)")] = None,
    prefix: Annotated[Optional[str], typer.Option(help="env.hcl prefix (default: PREFIX, else asked [HVPN])")] = None,
    env: Annotated[Optional[str], typer.Option(help="env.hcl env (default: ENV, else asked [PRD])")] = None,
    main_region: Annotated[
        Optional[str], typer.Option(help="Region holding the parameters (default: AWS_MAIN_REGION, else asked [ap-south-1])")
    ] = None,
    non_interactive: Annotated[
        bool, typer.Option("--non-interactive", help="Never ask: defaults are used, a missing required value fails, confirmations are yes")
    ] = False,
):
    """Values: option > environment variable (.env of the current folder too) > asked"""
    load_dotenv()
    if profile:
        os.environ["AWS_PROFILE"] = profile
    ctx.obj = Settings(profile or None, prefix, env, main_region, non_interactive)


@app.command()
def show(ctx: typer.Context):
    """Deployment this folder points at (name prefix, parameter path, region, profile)"""
    s: Settings = ctx.obj
    try:
        typer.echo("name prefix  %s" % s.name_prefix)
        typer.echo("users        %s/USERS" % s.cp_path)
        typer.echo("wireguard    %s" % s.wireguard_path)
        typer.echo("main region  %s" % s.aws_main_region)
    except RequiredError as e:
        typer.echo("error: %s" % e, err=True)
        raise typer.Exit(1)
    typer.echo("profile      %s" % (os.environ.get("AWS_PROFILE") or "default chain"))
    typer.echo(".env         %s" % (os.path.abspath(".env") if os.path.isfile(".env") else "none in this folder"))


def main():
    app()
