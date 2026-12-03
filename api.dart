import 'dart:convert';
import 'dart:io';
import 'package:mysql_dart/mysql_dart.dart';

Future<MySQLConnection> abrirConexao() async {
  final conexao = await MySQLConnection.createConnection(
    host: '127.0.0.1',
    port: 3306,
    userName: 'root',
    password: '',
    databaseName: 'oficinageral',
    secure: false,
  );

  await conexao.connect();
  return conexao;
}

Future<void> responder(HttpResponse resposta, int status, Object dados) async {
  resposta.statusCode = status;
  resposta.headers.contentType =
      ContentType('application', 'json', charset: 'utf-8');
  resposta.write(jsonEncode(dados));
  await resposta.close();
}

Future<Map<String, String>?> lerCarro(HttpRequest requisicao) async {
  final texto = await utf8.decoder.bind(requisicao).join();
  final dados = jsonDecode(texto);

  if (dados is! Map ||
      dados['marcaCarro'] is! String ||
      dados['placaCarro'] is! String ||
      dados['proprietarioCarro'] is! String) {
    return null;
  }

  final marca = (dados['marcaCarro'] as String).trim();
  final placa = (dados['placaCarro'] as String).trim();
  final proprietario = (dados['proprietarioCarro'] as String).trim();

  if (marca.isEmpty || placa.isEmpty || proprietario.isEmpty) {
    return null;
  }

  return {
    'marcaCarro': marca,
    'placaCarro': placa,
    'proprietarioCarro': proprietario,
  };
}

Future<Map<String, String>?> lerCliente(HttpRequest requisicao) async {
  final texto = await utf8.decoder.bind(requisicao).join();
  final dados = jsonDecode(texto);

  if (dados is! Map ||
      dados['nomeCliente'] is! String ||
      (dados['telefoneCliente'] != null &&
          dados['telefoneCliente'] is! String) ||
      (dados['emailCliente'] != null && dados['emailCliente'] is! String)) {
    return null;
  }

  final nome = (dados['nomeCliente'] as String).trim();
  final telefone = (dados['telefoneCliente'] ?? '').toString().trim();
  final email = (dados['emailCliente'] ?? '').toString().trim();

  if (nome.isEmpty) {
    return null;
  }

  return {
    'nomeCliente': nome,
    'telefoneCliente': telefone,
    'emailCliente': email,
  };
}

Future<Map<String, dynamic>?> lerEstoque(HttpRequest requisicao) async {
  final texto = await utf8.decoder.bind(requisicao).join();
  final dados = jsonDecode(texto);

  if (dados is! Map ||
      dados['marcaCarro'] is! String ||
      dados['modeloCarro'] is! String ||
      dados['anoCarro'] is! int ||
      dados['quantidadeCarro'] is! int) {
    return null;
  }

  final marca = (dados['marcaCarro'] as String).trim();
  final modelo = (dados['modeloCarro'] as String).trim();
  final ano = dados['anoCarro'] as int;
  final quantidade = dados['quantidadeCarro'] as int;

  if (marca.isEmpty || modelo.isEmpty || ano <= 0 || quantidade < 0) {
    return null;
  }

  return {
    'marcaCarro': marca,
    'modeloCarro': modelo,
    'anoCarro': ano,
    'quantidadeCarro': quantidade,
  };
}

Future<void> atender(HttpRequest requisicao) async {
  final metodo = requisicao.method;
  final partes = requisicao.uri.pathSegments;

  MySQLConnection? conexao;

  try {
    // Verifica a rota
    if (partes.isEmpty ||
        !['carros', 'cliente', 'estoque'].contains(partes.first) ||
        partes.length > 2) {
      await responder(
        requisicao.response,
        404,
        {'erro': 'Rota nao encontrada.'},
      );
      return;
    }

    // Verifica os métodos permitidos
    final colecao = partes.length == 1;

    final permitido = (colecao && (metodo == 'GET' || metodo == 'POST')) ||
        (!colecao && (metodo == 'PUT' || metodo == 'DELETE'));

    if (!permitido) {
      await responder(
        requisicao.response,
        405,
        {'erro': 'Metodo nao permitido.'},
      );
      return;
    }

    // Verifica o ID
    int? id;

    if (!colecao) {
      id = int.tryParse(partes[1]);

      if (id == null || id <= 0) {
        await responder(
          requisicao.response,
          400,
          {'erro': 'ID invalido.'},
        );
        return;
      }
    }

    Map<String, String>? carro;
    Map<String, String>? cliente;
    Map<String, dynamic>? estoque;

    // Lê os dados enviados no POST ou PUT
    if (metodo == 'POST' || metodo == 'PUT') {
      if (partes.first == 'cliente') {
        cliente = await lerCliente(requisicao);

        if (cliente == null) {
          await responder(requisicao.response, 400,
              {'erro': 'Informe um nomeCliente válido.'});
          return;
        }
      } else if (partes.first == 'estoque') {
        estoque = await lerEstoque(requisicao);

        if (estoque == null) {
          await responder(requisicao.response, 400, {
            'erro':
                'Informe marcaCarro, modeloCarro, anoCarro e quantidadeCarro válidos.'
          });
          return;
        }
      } else {
        carro = await lerCarro(requisicao);

        if (carro == null) {
          await responder(requisicao.response, 400,
              {'erro': 'Informe marcaCarro, placaCarro e proprietarioCarro.'});
          return;
        }
      }
    }

    // Abre conexão com o banco
    conexao = await abrirConexao();

    // =========================
    // GET
    // =========================

    if (metodo == 'GET') {
      // GET /cliente
      if (partes.first == 'cliente') {
        final resultado = await conexao.execute(
          'SELECT `idCliente`, `nomeCliente`, `telefoneCliente`, '
          '`emailCliente` '
          'FROM `tabelacadastrocliente` '
          'ORDER BY `idCliente`',
        );

        final clientes = resultado.rows.map((linha) {
          final dados = linha.assoc();

          return {
            'idCliente':
                int.tryParse(dados['idCliente'] ?? '') ?? dados['idCliente'],
            'nomeCliente': dados['nomeCliente'],
            'telefoneCliente': dados['telefoneCliente'],
            'emailCliente': dados['emailCliente'],
          };
        }).toList();

        await responder(
          requisicao.response,
          200,
          clientes,
        );

        return;
      }

      // GET /estoque
      if (partes.first == 'estoque') {
        final resultado = await conexao.execute(
          'SELECT `idEstoque`, `marcaCarro`, `modeloCarro`, '
          '`anoCarro`, `quantidadeCarro` '
          'FROM `tableestoquecarros` '
          'ORDER BY `idEstoque`',
        );

        final estoques = resultado.rows.map((linha) {
          final dados = linha.assoc();

          return {
            'idEstoque':
                int.tryParse(dados['idEstoque'] ?? '') ?? dados['idEstoque'],
            'marcaCarro': dados['marcaCarro'],
            'modeloCarro': dados['modeloCarro'],
            'anoCarro':
                int.tryParse(dados['anoCarro'] ?? '') ?? dados['anoCarro'],
            'quantidadeCarro': int.tryParse(dados['quantidadeCarro'] ?? '') ??
                dados['quantidadeCarro'],
          };
        }).toList();

        await responder(
          requisicao.response,
          200,
          estoques,
        );

        return;
      }

      // GET /carros
      final resultado = await conexao.execute(
        'SELECT `idCarro`, `marcaCarro`, `placaCarro`, '
        '`proprietarioCarro` '
        'FROM `tabelaCadastroCarros` '
        'ORDER BY `idCarro`',
      );

      final carros = resultado.rows.map((linha) {
        final dados = linha.assoc();

        return {
          'idCarro': int.tryParse(dados['idCarro'] ?? '') ?? dados['idCarro'],
          'marcaCarro': dados['marcaCarro'],
          'placaCarro': dados['placaCarro'],
          'proprietarioCarro': dados['proprietarioCarro'],
        };
      }).toList();

      await responder(
        requisicao.response,
        200,
        carros,
      );

      return;
    }

    // =========================
    // POST
    // =========================

    if (metodo == 'POST') {
      // POST /cliente
      if (partes.first == 'cliente') {
        await conexao.execute(
          'INSERT INTO `tabelacadastrocliente` '
          '(`nomeCliente`, `telefoneCliente`, `emailCliente`) '
          'VALUES (:nome, :telefone, :email)',
          {
            'nome': cliente!['nomeCliente'],
            'telefone': cliente['telefoneCliente'],
            'email': cliente['emailCliente'],
          },
        );

        final resultadoId = await conexao.execute(
          'SELECT LAST_INSERT_ID() AS id',
        );

        final novoId = int.tryParse(
          resultadoId.rows.first.colByName('id') ?? '',
        );

        await responder(
          requisicao.response,
          201,
          {
            'idCliente': novoId,
            ...cliente,
          },
        );

        return;
      }

      // POST /estoque
      if (partes.first == 'estoque') {
        await conexao.execute(
          'INSERT INTO `tableestoquecarros` '
          '(`marcaCarro`, `modeloCarro`, `anoCarro`, `quantidadeCarro`) '
          'VALUES (:marca, :modelo, :ano, :quantidade)',
          {
            'marca': estoque!['marcaCarro'],
            'modelo': estoque['modeloCarro'],
            'ano': estoque['anoCarro'],
            'quantidade': estoque['quantidadeCarro'],
          },
        );

        final resultadoId = await conexao.execute(
          'SELECT LAST_INSERT_ID() AS id',
        );

        final novoId = int.tryParse(
          resultadoId.rows.first.colByName('id') ?? '',
        );

        await responder(
          requisicao.response,
          201,
          {
            'idEstoque': novoId,
            ...estoque,
          },
        );

        return;
      }

      // POST /carros
      await conexao.execute(
        'INSERT INTO `tabelaCadastroCarros` '
        '(`marcaCarro`, `placaCarro`, `proprietarioCarro`) '
        'VALUES (:marca, :placa, :proprietario)',
        {
          'marca': carro!['marcaCarro'],
          'placa': carro['placaCarro'],
          'proprietario': carro['proprietarioCarro'],
        },
      );

      final resultadoId = await conexao.execute(
        'SELECT LAST_INSERT_ID() AS id',
      );

      final novoId = int.tryParse(
        resultadoId.rows.first.colByName('id') ?? '',
      );

      await responder(
        requisicao.response,
        201,
        {
          'idCarro': novoId,
          ...carro,
        },
      );

      return;
    }

    // =========================
    // VERIFICA SE EXISTE
    // =========================

    final existente = partes.first == 'cliente'
        ? await conexao.execute(
            'SELECT `idCliente` FROM `tabelacadastrocliente` WHERE `idCliente` = :id',
            {'id': id},
          )
        : partes.first == 'estoque'
            ? await conexao.execute(
                'SELECT `idEstoque` FROM `tableestoquecarros` WHERE `idEstoque` = :id',
                {'id': id},
              )
            : await conexao.execute(
                'SELECT `idCarro` FROM `tabelaCadastroCarros` WHERE `idCarro` = :id',
                {'id': id},
              );

    if (existente.rows.isEmpty) {
      await responder(
        requisicao.response,
        404,
        {
          'erro': partes.first == 'cliente'
              ? 'Cliente nao encontrado.'
              : partes.first == 'estoque'
                  ? 'Item de estoque nao encontrado.'
                  : 'Carro nao encontrado.'
        },
      );
      return;
    }

    // =========================
    // PUT
    // =========================

    if (metodo == 'PUT') {
      // PUT /cliente/{id}
      if (partes.first == 'cliente') {
        await conexao.execute(
          'UPDATE `tabelacadastrocliente` SET '
          '`nomeCliente` = :nome, '
          '`telefoneCliente` = :telefone, '
          '`emailCliente` = :email '
          'WHERE `idCliente` = :id',
          {
            'nome': cliente!['nomeCliente'],
            'telefone': cliente['telefoneCliente'],
            'email': cliente['emailCliente'],
            'id': id,
          },
        );

        await responder(
          requisicao.response,
          200,
          {
            'mensagem': 'Cliente atualizado.',
            'idCliente': id,
            ...cliente,
          },
        );

        return;
      }

      // PUT /estoque
      if (partes.first == 'estoque') {
        await conexao.execute(
          'UPDATE `tableestoquecarros` SET '
          '`marcaCarro` = :marca, '
          '`modeloCarro` = :modelo, '
          '`anoCarro` = :ano, '
          '`quantidadeCarro` = :quantidade '
          'WHERE `idEstoque` = :id',
          {
            'marca': estoque!['marcaCarro'],
            'modelo': estoque['modeloCarro'],
            'ano': estoque['anoCarro'],
            'quantidade': estoque['quantidadeCarro'],
            'id': id,
          },
        );

        await responder(
          requisicao.response,
          200,
          {
            'mensagem': 'Estoque atualizado.',
            'idEstoque': id,
            ...estoque,
          },
        );

        return;
      }

      // PUT /carros/{id}
      await conexao.execute(
        'UPDATE `tabelaCadastroCarros` SET '
        '`marcaCarro` = :marca, '
        '`placaCarro` = :placa, '
        '`proprietarioCarro` = :proprietario '
        'WHERE `idCarro` = :id',
        {
          'marca': carro!['marcaCarro'],
          'placa': carro['placaCarro'],
          'proprietario': carro['proprietarioCarro'],
          'id': id,
        },
      );

      await responder(
        requisicao.response,
        200,
        {
          'mensagem': 'Carro atualizado.',
          'idCarro': id,
          ...carro,
        },
      );

      return;
    }

    // =========================
    // DELETE
    // =========================

    if (metodo == 'DELETE') {
      // DELETE /estoque/{id}
      if (partes.first == 'estoque') {
        await conexao.execute(
          'DELETE FROM `tableestoquecarros` '
          'WHERE `idEstoque` = :id',
          {'id': id},
        );

        await responder(
          requisicao.response,
          200,
          {'mensagem': 'Item do estoque excluido.'},
        );

        return;
      }
      // DELETE /cliente/{id}
      if (partes.first == 'cliente') {
        await conexao.execute(
          'DELETE FROM `tabelacadastrocliente` '
          'WHERE `idCliente` = :id',
          {'id': id},
        );

        await responder(
          requisicao.response,
          200,
          {'mensagem': 'Cliente excluido.'},
        );

        return;
      }

      // DELETE /carros/{id}
      await conexao.execute(
        'DELETE FROM `tabelaCadastroCarros` '
        'WHERE `idCarro` = :id',
        {'id': id},
      );

      await responder(
        requisicao.response,
        200,
        {'mensagem': 'Carro excluido.'},
      );

      return;
    }
  } on FormatException {
    await responder(
      requisicao.response,
      400,
      {'erro': 'JSON invalido.'},
    );
  } catch (erro, pilha) {
    stderr.writeln('Erro na API: $erro');
    stderr.writeln(pilha);

    await responder(
      requisicao.response,
      500,
      {'erro': 'Erro interno no servidor ou no banco de dados.'},
    );
  } finally {
    await conexao?.close();
  }
}

Future<void> main() async {
  final servidor = await HttpServer.bind(
    InternetAddress.loopbackIPv4,
    8080,
  );

  print('API OficinaGeral em http://localhost:8080/carros');

  await for (final requisicao in servidor) {
    atender(requisicao);
  }
}
