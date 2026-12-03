# OpenID Federation: Trust Chain 最小デモ

詳細な構築・操作手順についてはNTT DATA TECHの該当記事をご覧ください。以下には記事への移管確認まで、既存の実行手順・検証上の注意事項も残しています。

## 参考元

- [OpenID Federation 1.0](https://openid.net/specs/openid-federation-1_0.html)
- [第三者ソフトウェアと設計参考元](THIRD_PARTY_NOTICES.md)

## 既存ソフトウェアの利用範囲

Nimbus OAuth 2.0 / OpenID Connect SDK 11.38.2、Nimbus JOSE + JWT、jwt-cli 6.2.0、jq等を利用します。依存関係と出典は上記NOTICEを参照してください。

## 本リポジトリでの変更・追加内容

`src/main/java/local/oidf/` のTrustee・Trust Anchor・Trustorの最小実装、鍵・文書の初期化、チェーン検証、テストおよびコンテナ構成は、学習用の独立した実装です。仕様の一部を対象とするもので、完全準拠や認証を主張しません。

## ライセンス

第三者ソフトウェアのライセンスは [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) を参照してください。独立した追加実装は [MIT License](LICENSE) で提供します。第三者ソフトウェアにはその元のライセンスが適用されます。

## ハンズオンの概要

参加者は **Trustor（検証する側）** として、**Trustee（検証対象）** が、あらかじめ信頼している **Trust Anchor** につながることを確認します。Trustor コンテナのシェルで、文書の取得から署名検証まで操作します。

1. **Trustee の Entity Configuration を取得する。** JWT のペイロード全体を読み、`authority_hints` から次に問い合わせる Anchor を特定します。
2. **Trust Anchor に問い合わせる。** Anchor の Entity Configuration に記された `federation_fetch_endpoint` に Trustee の Entity ID を渡し、Anchor がその Trustee について発行した Subordinate Statement を取得します。
3. **文書の署名を順に確かめる。** Trustor に事前設定された Anchor の公開鍵で Anchor の文書と Subordinate Statement を検証し、そこに載っている Trustee の公開鍵で Trustee の文書を検証します。
4. **チェーンの判定を確認する。** 3文書がそろったときの `TRUSTED` を確認し、鍵を取り違えた場合や Subordinate Statement が欠けた場合の結果も試します。

取得時には JWT に書かれた値を使って次の問い合わせを組み立てます。署名検証では、どの文書をどこから得た公開鍵で確かめるかを追います。

## 起動

```sh
docker compose build
docker compose up --wait -d trustee trust-anchor
```

Trustor イメージには `curl`、`jq`、`jwt-cli`（コマンド名は `jwt`）が入っています。Trustor は公式の Linux x86-64 バイナリを使うため、ARM64 ホストでは Docker の amd64 エミュレーションが必要です。

停止:

```sh
docker compose down
```

初期化し直す（鍵・登録を作り直す）:

```sh
docker compose down --volumes
```

## 社内プロキシ（SSL inspection）対策: 任意のCA証明書を追加

社内プロキシ経由のビルドで Maven や `jwt-cli` のダウンロードに証明書エラーが出る場合、プロキシのルート CA 証明書（PEM 形式）を [certs/](certs/) に置いてください。

- [certs/](certs/) 配下の証明書は `.gitignore` 対象です（コミットしません）
- 追加/削除したら `docker compose build --no-cache` で反映してください

## Trustor（体験者）が JWT を取得して検証する

リポジトリのルートで Trustor のシェルを開きます。以降の手順は同じシェルで実行します。JWT と取り出した鍵はコンテナの `/tmp` に保存され、シェルを抜けるとコンテナごと削除されます。

デモの初期化時に HTTPS の信頼設定を用意します。Trustor 内の `curl` は、その設定を使って接続先の TLS 証明書を検証します。

```sh
docker compose run --rm --entrypoint sh trustor
```

```sh
cd /tmp
```

### 1. Trustee の文書を取得し、`authority_hints` を読む

Trustee の Entity ID `https://trustee:8443` から Entity Configuration を取得し、JWT のペイロード全体を表示します。ここではクレームを読み取ります。署名は手順 4 以降で検証します。

```sh
curl -fsS https://trustee:8443/.well-known/openid-federation -o trustee.jwt
jwt decode --json - < trustee.jwt | jq '.payload'
```

表示された JSON の最上位で、次の2項目を探します。

- `authority_hints[0]` の `https://trust-anchor:8443` が、次に問い合わせる Anchor の Entity ID です。
- `sub` の `https://trustee:8443` が、手順 3 で問い合わせの対象にする Trustee の Entity ID です。

### 2. Anchor の文書を取得し、`federation_fetch_endpoint` を読む

手順 1 の `authority_hints` が指す `https://trust-anchor:8443` に進みます。

```sh
curl -fsS https://trust-anchor:8443/.well-known/openid-federation -o anchor.jwt
jwt decode --json - < anchor.jwt | jq '.payload'
```

表示された JSON の `metadata` → `federation_entity` → `federation_fetch_endpoint` をたどります。そこにある `https://trust-anchor:8443/fetch` が、次に Subordinate Statement を問い合わせる URL です。

### 3. Anchor に Trustee の Subordinate Statement を問い合わせる

手順 2 で読んだ `federation_fetch_endpoint` に、手順 1 で読んだ Trustee の `sub` を渡します。

```sh
curl -fsS --get \
  --data-urlencode 'sub=https://trustee:8443' \
  https://trust-anchor:8443/fetch -o trustee-subordinate.jwt
jwt decode --json - < trustee-subordinate.jwt | jq '.payload'
```

表示された JSON の最上位で、次の3項目を探します。

- `iss` の `https://trust-anchor:8443` が、この文書の発行者です。
- `sub` の `https://trustee:8443` が、この文書の対象です。
- `jwks` に対象の Trustee の公開鍵セットがあります。この文書の署名を手順 4 で確認した後、手順 5 でこの鍵を使います。

### 4. Anchor の署名を事前設定の鍵で検証する

`/data/anchor-jwks.json` は Trustor が事前に信頼する署名用の公開鍵セット（JWKS）です。Anchor の Entity Configuration と Subordinate Statement の両方をこの鍵で検証します。`--secret @ファイル名` は `jwt-cli` に検証用の鍵ファイルを指定するオプションです。

```sh
jwt decode --alg RS256 --secret @/data/anchor-jwks.json - < anchor.jwt
jwt decode --alg RS256 --secret @/data/anchor-jwks.json - < trustee-subordinate.jwt
```

どちらも成功するとヘッダーとクレームが表示され、終了コードは `0` です。Subordinate Statement の `iss` と `sub` を見て、Anchor が Trustee について発行した文書であることを確認します。

### 5. Anchor が提示した鍵で Trustee の署名を検証する

署名を確認できた Subordinate Statement から `jwks` を取り出し、Trustee の Entity Configuration の検証に使います。

```sh
jwt decode --json - < trustee-subordinate.jwt | jq -e '.payload.jwks' > trustee-from-anchor.json
jwt decode --alg RS256 --secret @trustee-from-anchor.json - < trustee.jwt
```

Trustee 自身の文書に載った鍵でも自己署名を確認できます。その鍵が Anchor とどうつながるかは、手順 4 で署名を確認した Subordinate Statement が示します。

```sh
jwt decode --json - < trustee.jwt | jq -e '.payload.jwks' > trustee-self.json
jwt decode --alg RS256 --secret @trustee-self.json - < trustee.jwt
```

同じ Trustee の鍵で Subordinate Statement の検証を試すと、Anchor の `kid` に対応する鍵が見つからず、終了コードは `1` になります。

```sh
jwt decode --alg RS256 --secret @trustee-self.json - < trustee-subordinate.jwt
```

### 6. Trustor の判定と照合する

同じ JWT で Trustor の判定を実行します。Trustor は署名に加えて、ヘッダー、発行者と対象、発行時刻と有効期限などを確認し、チェーン全体を判定します。

```sh
trustor chain verify-files trustee trustee.jwt trustee-subordinate.jwt anchor.jwt
```

`TRUSTED` を確認したら、第2の JWT パスを `-` に変えて再実行します。Trustee の自己署名と Anchor の署名は通り、Anchor が Trustee について発行した文書がないため `NOT_TRUSTED: MISSING_SUBORDINATE` になります。

```sh
trustor chain verify-files trustee trustee.jwt - anchor.jwt
```
